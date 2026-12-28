import Carbon.HIToolbox
import Foundation

extension ClipboardShortcut {
    var modifiers: UInt32 {
        switch self {
        case .commandShiftV: return UInt32(cmdKey | shiftKey)
        case .commandOptionV: return UInt32(cmdKey | optionKey)
        case .controlOptionV: return UInt32(controlKey | optionKey)
        case .optionV: return UInt32(optionKey)
        case .off: return 0
        }
    }
}

@MainActor
protocol ClipboardShortcutRegistering: AnyObject {
    func register(_ shortcut: ClipboardShortcut, action: @escaping () -> Void) throws
    func unregister()
}

enum ShortcutRegistrationError: Error {
    case inUse
}

final class CarbonShortcut: ClipboardShortcutRegistering {
    private nonisolated static let signature: OSType = 0x50425354 // PBST
    private static var lastID: UInt32 = 0
    private static weak var current: CarbonShortcut?
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private var activeID: UInt32 = 0
    private var action: (() -> Void)?

    func register(_ shortcut: ClipboardShortcut, action: @escaping () -> Void) throws {
        guard shortcut != .off else {
            unregister()
            return
        }
        if handler == nil {
            var keyPress = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                         eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var key = EventHotKeyID()
                let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                               EventParamType(typeEventHotKeyID), nil,
                                               MemoryLayout<EventHotKeyID>.size, nil, &key)
                guard result == noErr, key.signature == CarbonShortcut.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                // Only pass the numeric identifier across the Carbon callback boundary.
                let id = key.id
                Task { @MainActor in
                    guard let owner = CarbonShortcut.current, owner.activeID == id else { return }
                    owner.action?()
                }
                return noErr
            }, 1, &keyPress, nil, &handler)
            guard status == noErr else { throw Self.error(status) }
        }

        // Register first so that a collision keeps the existing binding intact.
        var next: EventHotKeyRef?
        Self.lastID &+= 1
        let id = EventHotKeyID(signature: Self.signature, id: Self.lastID)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_V), shortcut.modifiers, id,
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &next)
        guard status == noErr, let next else {
            if hotKey == nil { unregister() }
            throw Self.error(status)
        }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        self.hotKey = next
        activeID = id.id
        self.action = action
        Self.current = self
    }

    private static func error(_ status: OSStatus) -> any Error {
        if status == eventHotKeyExistsErr { return ShortcutRegistrationError.inUse }
        return NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }

    func unregister() {
        if Self.current === self { Self.current = nil }
        action = nil
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
    }

    isolated deinit { unregister() }
}
