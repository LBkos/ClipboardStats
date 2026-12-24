import AppKit
import ImageIO

/// A row can disappear while a preview is loading. Keep the pending task in
/// the cache so other rows can reuse it, and evicted entries cannot reinsert themselves.
@MainActor
final class ThumbnailCache {
    private final class Entry {
        var image: NSImage?
        var loading: Task<CGImage?, Never>?
    }

    private let entries = NSCache<NSUUID, Entry>()

    init() {
        entries.countLimit = 16
        entries.totalCostLimit = 16 * 1024 * 1024
    }

    func insertDemo(_ image: NSImage, for id: UUID) {
        let entry = Entry()
        entry.image = image
        entries.setObject(entry, forKey: id as NSUUID)
    }

    func remove(_ id: UUID) {
        entries.removeObject(forKey: id as NSUUID)
    }

    func removeAll() {
        entries.removeAllObjects()
    }

    func image(for item: ClipItem, directory: URL?) async -> NSImage? {
        let key = item.id as NSUUID
        let entry: Entry
        if let cached = entries.object(forKey: key) {
            if let image = cached.image { return image }
            entry = cached
        } else {
            guard let directory, let name = item.thumbnailFileName else { return nil }
            let url = directory.appendingPathComponent(name)
            entry = Entry()
            entry.loading = Task.detached(priority: .userInitiated) {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return ClipboardImages.thumbnail(from: source)
            }
            let side = ClipboardImages.thumbnailPixels
            entries.setObject(entry, forKey: key, cost: side * side * 4)
        }

        let loaded = await entry.loading?.value
        guard entries.object(forKey: key) === entry else { return nil }
        guard let bitmap = loaded else {
            entries.removeObject(forKey: key)
            return nil
        }
        if let image = entry.image { return image }
        let image = NSImage(cgImage: bitmap, size: .zero)
        entry.image = image
        entry.loading = nil
        return image
    }
}
