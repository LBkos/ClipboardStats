import AppKit
import Carbon.HIToolbox

struct ClipboardNavigation {
    enum Key {
        case up, down, enter, space, escape

        init?(code: UInt16, modifiers: NSEvent.ModifierFlags = []) {
            guard modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else { return nil }
            switch Int(code) {
            case kVK_UpArrow: self = .up
            case kVK_DownArrow: self = .down
            case kVK_Return, kVK_ANSI_KeypadEnter: self = .enter
            case kVK_Space: self = .space
            case kVK_Escape: self = .escape
            default: return nil
            }
        }
    }

    enum Action: Equatable {
        case passThrough, handled, copy(ClipItem)
    }

    private(set) var selectedID: UUID?
    private(set) var preview: ClipItem?

    mutating func reset() { self = ClipboardNavigation() }

    mutating func showPreview(_ item: ClipItem) {
        guard item.kind != .files else { return }
        selectedID = item.id
        preview = item
    }

    mutating func closePreview() { preview = nil }

    mutating func handle(_ key: Key, sections: ClipboardSections?, editing: Bool,
                         repeating: Bool = false) -> Action {
        if key == .escape || key == .space {
            if preview != nil {
                if !repeating { closePreview() }
                return .handled
            }
            if key == .escape || editing { return .passThrough }
        }
        guard let sections, !sections.isEmpty else { return .passThrough }
        let rows = sections.pinned + sections.recent
        let current = selectedID.flatMap { id in rows.firstIndex { $0.id == id } }
        switch key {
        case .up, .down:
            guard preview == nil else { return .passThrough }
            let last = rows.count - 1
            let next = key == .down ? min(last, (current ?? -1) + 1) : max(0, (current ?? rows.count) - 1)
            selectedID = rows[next].id
        case .enter:
            if !repeating {
                guard selectedID == nil || current != nil else { return .handled }
                return .copy(rows[current ?? 0])
            }
        case .space:
            guard let current else { return .passThrough }
            if !repeating { showPreview(rows[current]) }
        case .escape:
            return .passThrough
        }
        return .handled
    }
}
