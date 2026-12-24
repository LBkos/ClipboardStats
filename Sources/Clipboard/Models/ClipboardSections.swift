import Foundation

struct ClipboardSections: Sendable {
    private(set) var pinned: [ClipItem] = []
    private(set) var recent: [ClipItem] = []
    var isEmpty: Bool { pinned.isEmpty && recent.isEmpty }

    init(_ items: [ClipItem] = []) {
        for item in items.sorted(by: { $0.date > $1.date }) {
            if item.pinned {
                pinned.append(item)
            } else {
                recent.append(item)
            }
        }
    }

    func filter(_ matches: (ClipItem) throws -> Bool) rethrows -> ClipboardSections {
        var result = ClipboardSections()
        result.pinned = try pinned.filter(matches)
        result.recent = try recent.filter(matches)
        return result
    }
}
