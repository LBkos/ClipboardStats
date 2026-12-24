import Foundation
import Testing
@testable import ClipboardStats

@MainActor
struct HistoryTests {
    private let broken = Data("[{".utf8)

    @Test func legacyIndexGetsBackupAndRecoversAfterDamage() async throws {
        let dir = try TestDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let legacy = try encoder.encode([ClipItem(kind: .text, text: "legacy", pinned: true)])
        let index = dir.url("history.json")
        try legacy.write(to: index)
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(store.warning == nil)
        #expect(try Data(contentsOf: dir.url("history.backup.json")) == legacy)
        store.addText("recent", source: nil)
        await store.waitForPendingChanges()
        try broken.write(to: index)

        let restored = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(restored.items.map(\.text) == ["recent", "legacy"])
        #expect(restored.items.last?.pinned == true)
        #expect(try Data(contentsOf: index) == Data(contentsOf: dir.url("history.backup.json")))
        restored.addText("next", source: nil)
        await restored.waitForPendingChanges()
        let reopened = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(reopened.items.map(\.text) == ["next", "recent", "legacy"])
    }

    @Test func validJSONWithMissingPayloadCannotReplaceTheBackup() async throws {
        let dir = try TestDirectory()
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        store.addText("original", source: nil)
        await store.waitForPendingChanges()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let invalid = try encoder.encode([ClipItem(kind: .text)])
        try invalid.write(to: dir.url("history.json"))
        let recovered = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(recovered.items.first?.text == "original")
    }

    @Test func missingPrimaryAndDamagedBackupAreRepairedIndependently() async throws {
        let dir = try TestDirectory()
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        store.addText("latest", source: nil)
        await store.waitForPendingChanges()
        let backup = dir.url("history.backup.json")
        try broken.write(to: backup)
        let repaired = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(repaired.warning == nil)
        #expect(try Data(contentsOf: backup) == Data(contentsOf: dir.url("history.json")))
        try dir.manager.removeItem(at: dir.url("history.json"))
        let restored = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(restored.items.first?.text == "latest")
        #expect(dir.exists("history.json"))
    }

    @Test(arguments: [true, false])
    func cannotOverwriteUnrecoverableIndex(hasBrokenBackup: Bool) async throws {
        let dir = try TestDirectory()
        let index = dir.url("history.json")
        let backup = dir.url("history.backup.json")
        try broken.write(to: index)
        if hasBrokenBackup { try broken.write(to: backup) }
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(store.warning != nil)
        store.addText("new", source: nil)
        store.clearUnpinned()
        await store.waitForPendingChanges()
        #expect(try Data(contentsOf: index) == broken)
        if hasBrokenBackup {
            #expect(try Data(contentsOf: backup) == broken)
        } else {
            #expect(!dir.exists("history.backup.json"))
        }
        let repository = ClipboardIndex(directory: dir.root)
        #expect(throws: (any Error).self) { try repository.load() }
        #expect(throws: (any Error).self) { try repository.save([]) }
        #expect(try Data(contentsOf: index) == broken)
    }

    @Test func clearAndDeleteDoNotResurrectPrivateEntries() async throws {
        let dir = try TestDirectory()
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        store.addText("pinned", source: nil)
        await store.waitForPendingChanges()
        store.togglePin(try #require(store.items.first))
        store.addText("sensitive", source: nil)
        store.clearUnpinned()
        await store.waitForPendingChanges()
        try broken.write(to: dir.url("history.json"))
        let recovered = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(recovered.items.map(\.text) == ["pinned"])
        recovered.delete(try #require(recovered.items.first))
        await recovered.waitForPendingChanges()
        try broken.write(to: dir.url("history.json"))
        let empty = ClipboardViewModel(directory: dir.root, watch: false)
        #expect(empty.items.isEmpty && empty.warning == nil)
    }

    @Test func writeFailureRetainsImagesAndLastValidBackup() async throws {
        let dir = try TestDirectory()
        let repository = ClipboardIndex(directory: dir.root)
        _ = try repository.load()
        let id = UUID()
        let name = "\(id.uuidString).png"
        try dir.file("images/" + name)
        try repository.save([ClipItem(id: id, kind: .image, imageFileName: name)])
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        let backup = try Data(contentsOf: dir.url("history.backup.json"))
        try dir.manager.moveItem(at: dir.url("history.json"), to: dir.url("old.json"))
        try dir.file("history.json/blocked")
        store.clearUnpinned()
        await store.waitForPendingChanges()
        #expect(store.warning != nil)
        #expect(store.items.first?.id == id)
        #expect(dir.exists("images/" + name))
        #expect(try Data(contentsOf: dir.url("history.backup.json")) == backup)
    }

    @Test func explicitResetClearsBothCopiesAndOwnedImages() throws {
        let dir = try TestDirectory()
        try broken.write(to: dir.url("history.json"))
        let file = "images/\(UUID().uuidString).png"
        try dir.file(file)
        try dir.file("images/other.png")
        let store = ClipboardViewModel(directory: dir.root, watch: false)
        try store.clearAll()
        #expect(!dir.exists(file) && dir.exists("images/other.png"))
        #expect(try Data(contentsOf: dir.url("history.json")) == Data("[]".utf8))
        #expect(try Data(contentsOf: dir.url("history.backup.json")) == Data("[]".utf8))
    }
}
