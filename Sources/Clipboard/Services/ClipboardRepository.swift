import Foundation
import OSLog
import Synchronization

/// The serial queue preserves submission order, including shutdown and CLI barriers.
/// All mutable storage lives behind one lock and never crosses an isolation boundary.
final class ClipboardRepository: Sendable {
    typealias Snapshot = ClipboardHistory.Snapshot
    typealias Change = ClipboardHistory.Change
    typealias Completion = @MainActor @Sendable (Result<Snapshot, Error>) -> Void

    let images: URL
    private let queue: DispatchQueue
    private let storage: Mutex<Storage>

    init(directory: URL, queue: DispatchQueue) {
        let state = Storage(directory: directory)
        images = state.images
        storage = Mutex(state)
        self.queue = queue
    }

    func load(cutoff: Date?, completion: @escaping Completion) {
        enqueue({ try $0.load(cutoff: cutoff) }, completion: completion)
    }

    func commit(_ change: Change, completion: @escaping Completion) {
        enqueue({ try $0.commit(change) }, completion: completion)
    }

    private func enqueue(_ operation: @escaping @Sendable (inout Storage) throws -> Snapshot,
                         completion: @escaping Completion) {
        queue.async { [self] in
            let result = Result { try storage.withLock { try operation(&$0) } }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// The CLI has no main run loop to await callbacks.
    func loadSynchronously(cutoff: Date?) throws -> Snapshot {
        try queue.sync { try storage.withLock { try $0.load(cutoff: cutoff) } }
    }

    func reset() throws {
        try queue.sync { try storage.withLock { try $0.reset() } }
    }

    func drain() { queue.sync {} }

    func waitForPendingChanges() async {
        await withCheckedContinuation { continuation in
            queue.async {
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }

    private struct Storage {
        private static let log = Logger(subsystem: "local.pasteboard.app", category: "history")
        private let index: ClipboardIndex
        private var committed: [ClipItem] = []
        var images: URL { index.images }

        init(directory: URL) {
            index = ClipboardIndex(directory: directory)
        }

        mutating func load(cutoff: Date? = nil) throws -> Snapshot {
            committed = try index.load().filter { item in
                guard item.kind == .image, let name = item.imageFileName else { return true }
                return FileManager.default.fileExists(atPath: images.appendingPathComponent(name).path)
            }
            if let cutoff, committed.contains(where: { !$0.pinned && $0.date < cutoff }) {
                return try commit(.expire(before: cutoff))
            }
            return Snapshot(items: committed, backupAvailable: index.backupAvailable)
        }

        mutating func commit(_ change: Change) throws -> Snapshot {
            var next = committed
            if case .capture(var item, let data?) = change {
                let names = try ClipboardImages.save(data, id: item.id, in: images)
                item.imageFileName = names.imageFileName
                item.thumbnailFileName = names.thumbnailFileName
                Change.capture(item).apply(to: &next)
                do {
                    try index.save(next)
                } catch {
                    deleteFiles(for: item)
                    throw error
                }
            } else {
                change.apply(to: &next)
                try index.save(next)
            }

            let kept = Set(next.map(\.id))
            for item in committed where item.kind == .image && !kept.contains(item.id) {
                deleteFiles(for: item)
            }
            committed = next
            return Snapshot(items: next, backupAvailable: index.backupAvailable)
        }

        private func deleteFiles(for item: ClipItem) {
            for name in [item.imageFileName, item.thumbnailFileName].compactMap({ $0 }) {
                if unlink(images.appendingPathComponent(name).path) != 0 && errno != ENOENT {
                    let code = errno
                    Self.log.error("Clipboard image removal failed, code \(code)")
                }
            }
        }

        mutating func reset() throws {
            try index.reset()
            committed.removeAll()
            for url in try FileManager.default.contentsOfDirectory(at: images, includingPropertiesForKeys: nil) {
                let name = url.lastPathComponent
                guard let id = UUID(uuidString: String(name.prefix(36))),
                      name == "\(id.uuidString).png" || name == "\(id.uuidString)-thumb.png" else { continue }
                guard unlink(url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
            }
        }
    }
}
