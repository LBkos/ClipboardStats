import Foundation

/// Normalize once per item during a search. Matching UTF-8 bytes keeps long
/// text searches cheap, while NFC lets composed and decomposed accents match.
actor ClipboardSearchIndex {
    private struct Entry {
        let item: ClipItem
        let content: Data
        let app: Data

        init(_ item: ClipItem) {
            self.item = item
            content = normalize(item.previewText)
            app = normalize(item.appName ?? "")
        }

        func isCurrent(for other: ClipItem) -> Bool {
            item.kind == other.kind && item.text == other.text
                && item.files == other.files && item.appName == other.appName
        }
    }

    private let maxCachedBytes: Int
    private var entries: [UUID: Entry] = [:]

    init(maxCachedBytes: Int = 32 * 1024 * 1024) {
        self.maxCachedBytes = maxCachedBytes
    }

    private static func normalize(_ value: String) -> Data {
        Data(value.lowercased().precomposedStringWithCanonicalMapping.utf8)
    }

    func search(_ all: ClipboardSections, term: String) throws -> ClipboardSections {
        try Task.checkCancellation()
        let needle = Self.normalize(term)
        var updated: [UUID: Entry] = [:]
        var remaining = maxCachedBytes
        let result = try all.filter { item in
            try Task.checkCancellation()
            let entry: Entry
            if let cached = entries[item.id], cached.isCurrent(for: item) {
                entry = cached
            } else {
                entry = Entry(item)
            }
            // Pinned items and long text are unbounded. Limit the retained
            // normalized bytes without truncating the content being searched.
            let cost = entry.content.count + entry.app.count
            if cost <= remaining {
                updated[item.id] = entry
                remaining -= cost
            }
            return entry.app.range(of: needle) != nil || entry.content.range(of: needle) != nil
        }
        entries = updated
        return result
    }
}
