import Foundation
import Testing
@testable import ClipboardStats

final class TestDirectory {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let manager = FileManager.default

    init() throws {
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
    }

    deinit { try? manager.removeItem(at: root) }

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }
    func exists(_ path: String) -> Bool { manager.fileExists(atPath: url(path).path) }

    @discardableResult
    func file(_ path: String, value: UInt8 = 65) throws -> URL {
        let file = url(path)
        try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: value, count: 65_536).write(to: file, options: .atomic)
        return file
    }

    func target(_ id: String) throws -> CleanupTarget {
        let catalog = CleanupCatalog.targets(home: root, temporaryDirectory: url("tmp"))
        return try #require(catalog.first { $0.id == id })
    }
}
