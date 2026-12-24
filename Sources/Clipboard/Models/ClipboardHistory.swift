import Foundation

enum ClipboardHistory {
    enum Change: Sendable {
        case capture(ClipItem, image: Data? = nil)
        case togglePin(UUID)
        case delete(UUID)
        case clearUnpinned
        case expire(before: Date)

        func apply(to items: inout [ClipItem]) {
            switch self {
            case .capture(var incoming, _):
                if let index = items.firstIndex(where: { existing in
                    guard existing.kind == incoming.kind else { return false }
                    switch existing.kind {
                    case .text: return existing.text == incoming.text
                    case .files: return existing.files == incoming.files
                    case .image: return false
                    }
                }) {
                    var duplicate = items.remove(at: index)
                    duplicate.date = incoming.date
                    if let name = incoming.appName { duplicate.appName = name }
                    if let id = incoming.appBundleID { duplicate.appBundleID = id }
                    incoming = duplicate
                }
                items.insert(incoming, at: 0)
            case .togglePin(let id):
                guard let index = items.firstIndex(where: { $0.id == id }) else { return }
                items[index].pinned.toggle()
                if !items[index].pinned {
                    // An old pin should not be evicted by the very action of unpinning it.
                    var recent = items.remove(at: index)
                    recent.date = Date()
                    items.insert(recent, at: 0)
                }
            case .delete(let id):
                items.removeAll { $0.id == id }
            case .clearUnpinned:
                items.removeAll { !$0.pinned }
            case .expire(let cutoff):
                items.removeAll { !$0.pinned && $0.date < cutoff }
            }

            // Pinned entries never consume the budget for new captures.
            var recent = 0
            var images = 0
            items.removeAll { item in
                guard !item.pinned else { return false }
                if item.kind == .image {
                    images += 1
                    if images > 16 { return true }
                }
                recent += 1
                return recent > 80
            }
        }
    }

    struct Snapshot: Sendable {
        let items: [ClipItem]
        let backupAvailable: Bool
    }
}
