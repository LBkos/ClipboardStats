import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
final class SystemPreferences {
    private(set) var shortcut: ClipboardShortcut = .off
    private(set) var shortcutError: String?
    private(set) var loginStatus: SMAppService.Status = .notRegistered
    private(set) var loginError: String?

    private static let shortcutKey = "clipboardShortcut"
    private let shortcuts: any ClipboardShortcutRegistering
    private let login: any LoginItemManaging
    private let defaults: UserDefaults
    @ObservationIgnored private var showClipboard: (() -> Void)?

    init(shortcuts: any ClipboardShortcutRegistering = CarbonShortcut(),
         login: any LoginItemManaging = AppLoginItem(),
         defaults: UserDefaults = .standard) {
        self.shortcuts = shortcuts
        self.login = login
        self.defaults = defaults
    }

    func start(_ showClipboard: @escaping () -> Void) {
        guard self.showClipboard == nil else { return }
        self.showClipboard = showClipboard
        let saved = defaults.string(forKey: Self.shortcutKey).flatMap(ClipboardShortcut.init(rawValue:))
        applyShortcut(saved ?? .commandShiftV, persist: false)
        refreshLoginStatus()
    }

    func stop() {
        guard showClipboard != nil else { return }
        showClipboard = nil
        shortcuts.unregister()
        shortcut = .off
    }

    func selectShortcut(_ choice: ClipboardShortcut) {
        applyShortcut(choice, persist: true)
    }

    private func applyShortcut(_ choice: ClipboardShortcut, persist: Bool) {
        guard let showClipboard else { return }
        do {
            if choice == .off {
                shortcuts.unregister()
            } else if choice != shortcut {
                try shortcuts.register(choice, action: showClipboard)
            }
            shortcut = choice
            shortcutError = nil
            if persist { defaults.set(choice.rawValue, forKey: Self.shortcutKey) }
        } catch ShortcutRegistrationError.inUse {
            shortcutError = "\(choice.title) is in use. Choose another shortcut."
        } catch {
            shortcutError = "Could not register \(choice.title). \(error.localizedDescription)"
        }
    }

    var loginRequested: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    func refreshLoginStatus() {
        guard showClipboard != nil else { return }
        let current = login.status
        if current != loginStatus { loginError = nil }
        loginStatus = current
    }

    func setLoginEnabled(_ enabled: Bool) {
        guard showClipboard != nil else { return }
        refreshLoginStatus()
        guard enabled != loginRequested else { return }
        do {
            try login.setEnabled(enabled)
            loginError = nil
        } catch {
            loginError = "Could not change the login item. \(error.localizedDescription)"
        }
        loginStatus = login.status
    }

    func openLoginSettings() {
        guard showClipboard != nil else { return }
        login.openSettings()
    }
}
