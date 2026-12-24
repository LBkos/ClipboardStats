enum ClipboardRetention: Int, CaseIterable {
    case off = 0
    case oneHour = 3600
    case oneDay = 86400
    case oneWeek = 604800
    case oneMonth = 2592000

    var title: String {
        switch self {
        case .off: return "Never"
        case .oneHour: return "1 hour"
        case .oneDay: return "1 day"
        case .oneWeek: return "7 days"
        case .oneMonth: return "30 days"
        }
    }
}
