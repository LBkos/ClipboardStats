import Foundation

/// A whitelisted cleanup location. Paths are constructed from fixed components,
/// never from user input; cleanup only ever removes children of these roots.
struct CleanupTarget: Sendable {
    let id: String
    let title: String
    let detail: String
    let urls: [URL]
    let minimumAge: TimeInterval?
    let excludedNames: Set<String>
    let selectedByDefault: Bool

    init(id: String,
         title: String,
         detail: String,
         urls: [URL],
         minimumAge: TimeInterval? = nil,
         excludedNames: Set<String> = [],
         selectedByDefault: Bool = true) {
        self.id = id
        self.title = title
        self.detail = detail
        self.urls = urls
        self.minimumAge = minimumAge
        self.excludedNames = excludedNames
        self.selectedByDefault = selectedByDefault
    }
}

/// Rows contain presentation data only. Retaining a row never retains its file list.
struct CleanupCategory: Identifiable, Sendable {
    let target: CleanupTarget
    let size: Int64
    var selected: Bool
    var id: String { target.id }

    init(target: CleanupTarget, size: Int64) {
        self.target = target
        self.size = size
        selected = target.selectedByDefault
    }

    static var samples: [CleanupCategory] {
        [
            ("caches", "Application caches", 320_000_000),
            ("logs", "Logs", 18_000_000),
            ("temporary", "Temporary files", 64_000_000)
        ].map { id, title, size in
            let target = CleanupTarget(id: id, title: title, detail: "Sample data", urls: [])
            return CleanupCategory(target: target, size: Int64(size))
        }
    }
}

struct CleanupReview: Sendable {
    let categories: [CleanupCategory]
    let plans: [String: CleanupPlan]
}

struct CleanupResult: Sendable {
    let freed: Int64
    let failures: Int
}
