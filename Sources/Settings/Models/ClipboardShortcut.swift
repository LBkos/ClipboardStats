enum ClipboardShortcut: String, CaseIterable {
    case commandShiftV, commandOptionV, controlOptionV, optionV, off

    var title: String {
        switch self {
        case .commandShiftV: return "⇧⌘V"
        case .commandOptionV: return "⌥⌘V"
        case .controlOptionV: return "⌃⌥V"
        case .optionV: return "⌥V"
        case .off: return "Off"
        }
    }
}
