import Foundation
import OSLog

/// Keep two independently written copies of the latest index. A successful
/// clear or delete must also remove the entry from the recovery copy.
final class ClipboardIndex {
    private static let log = Logger(subsystem: "local.pasteboard.app", category: "history")
    private let index: URL
    private let backup: URL
    let images: URL
    private(set) var backupAvailable = false
    private var canWrite = false

    init(directory: URL) {
        index = directory.appendingPathComponent("history.json")
        backup = directory.appendingPathComponent("history.backup.json")
        images = directory.appendingPathComponent("images", isDirectory: true)
    }

    private func read(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            Self.log.error("Index read failed, code \((error as NSError).code)")
            throw error
        }
    }

    private func decode(_ data: Data) throws -> [ClipItem] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let items = try decoder.decode([ClipItem].self, from: data)
        var ids = Set<UUID>()
        for item in items {
            guard ids.insert(item.id).inserted else { throw CocoaError(.fileReadCorruptFile) }
            switch item.kind {
            case .text:
                guard item.text != nil else { throw CocoaError(.fileReadCorruptFile) }
            case .files:
                guard item.files?.isEmpty == false else { throw CocoaError(.fileReadCorruptFile) }
            case .image:
                guard item.imageFileName == "\(item.id.uuidString).png",
                      item.thumbnailFileName == nil || item.thumbnailFileName == "\(item.id.uuidString)-thumb.png"
                else { throw CocoaError(.fileReadCorruptFile) }
            }
        }
        return items
    }

    func load() throws -> [ClipItem] {
        canWrite = false
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        let primary = try read(index)
        if let primary {
            do {
                let items = try decode(primary)
                canWrite = true
                // Also covers migration from the original single-file format.
                updateBackup(primary, onlyIfNeeded: true)
                return items
            } catch {
                Self.log.error("Invalid clipboard index. Trying the recovery copy.")
            }
        }

        if let data = try read(backup) {
            let items = try decode(data)
            try data.write(to: index, options: .atomic)
            Self.log.notice("Restored the clipboard index from backup.")
            canWrite = true
            backupAvailable = true
            return items
        }
        guard primary == nil else { throw CocoaError(.fileReadCorruptFile) }
        canWrite = true
        backupAvailable = true
        return []
    }

    func save(_ items: [ClipItem]) throws {
        guard canWrite else { throw CocoaError(.fileWriteNoPermission) }
        try write(items)
    }

    // Only the explicit --reset command may replace an unreadable history.
    func reset() throws {
        try write([])
        guard backupAvailable else { throw CocoaError(.fileWriteUnknown) }
        canWrite = true
    }

    private func write(_ items: [ClipItem]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(items)
        try data.write(to: index, options: .atomic)
        updateBackup(data)
    }

    private func updateBackup(_ data: Data, onlyIfNeeded: Bool = false) {
        do {
            let existing = onlyIfNeeded ? try read(backup) : nil
            if existing != data {
                try data.write(to: backup, options: .atomic)
            }
            backupAvailable = true
        } catch {
            backupAvailable = false
            Self.log.error("Recovery copy unavailable, code \((error as NSError).code)")
        }
    }
}
