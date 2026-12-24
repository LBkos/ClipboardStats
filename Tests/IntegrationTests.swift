import AppKit
import Testing
@testable import ClipboardStats

@MainActor
struct IntegrationTests {
    @Test func firstPollAfterPauseDiscardsPrivateContentLeftDuringSleep() async throws {
        let directory = try TestDirectory()
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        store.preferences.pause(for: 60)
        board.clearContents()
        try #require(board.setString("private", forType: .string))
        let wake = Date.now.addingTimeInterval(120)
        store.poll(board, at: wake)
        store.poll(board, at: wake.addingTimeInterval(1))
        await store.waitForPendingChanges()
        #expect(store.preferences.pausedUntil == nil)
        #expect(store.items.isEmpty && !directory.exists("history.json"))
    }

    @Test func privacyFiltersRunBeforeRecording() async throws {
        let directory = try TestDirectory()
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        func write(_ value: String, _ marker: String? = nil) throws {
            board.clearContents()
            try #require(board.setString(value, forType: .string))
            if let marker {
                try #require(board.setString("app.private", forType: .init(marker)))
            }
        }
        store.preferences.exclude("app.private")
        try write("private")
        store.capture(from: board, sourceID: "APP.PRIVATE")
        store.capture(from: board, sourceID: nil)
        for marker in ["org.nspasteboard.source", "org.nspasteboard.TransientType", "org.nspasteboard.ConcealedType"] {
            try write(marker, marker)
            store.capture(from: board, sourceID: "app.good")
        }
        store.preferences.pause(for: 60)
        try write("while paused")
        store.capture(from: board, sourceID: "app.good")
        store.preferences.resume()
        await store.waitForPendingChanges()
        #expect(store.items.isEmpty && !directory.exists("history.json"))
        try write("allowed")
        store.capture(from: board, sourceID: "app.good")
        await store.waitForPendingChanges()
        #expect(store.items.map(\.text) == ["allowed"])
    }

    @Test func expirationAppliesAtStartupAndDuringRecordingEvenWhenPaused() async throws {
        let directory = try TestDirectory()
        let preferences = ClipboardPreferences(defaults: nil)
        let old = Date().addingTimeInterval(-90_000)
        let id = UUID()
        let image = ClipItem(id: id, kind: .image, imageFileName: "\(id).png",
                             thumbnailFileName: "\(id)-thumb.png", date: old)
        let repository = ClipboardIndex(directory: directory.root)
        _ = try repository.load()
        try directory.file("images/\(id).png")
        try directory.file("images/\(id)-thumb.png")
        try repository.save([ClipItem(kind: .text, text: "pin", date: old, pinned: true), image,
                             ClipItem(kind: .text, text: "recent")])
        preferences.retention = .oneDay
        let store = ClipboardViewModel(directory: directory.root, watch: false, preferences: preferences)
        #expect(store.items.map(\.text) == ["pin", "recent"])
        #expect(!directory.exists("images/\(id).png") && !directory.exists("images/\(id)-thumb.png"))
        preferences.pause(for: 30)
        store.expireHistory(at: Date().addingTimeInterval(90_000))
        await store.waitForPendingChanges()
        #expect(store.items.map(\.text) == ["pin"])
        #expect(try Data(contentsOf: directory.url("history.json")) == Data(contentsOf: directory.url("history.backup.json")))
        #expect(try ClipboardIndex(directory: directory.root).load().map(\.text) == ["pin"])
    }

    @Test func retentionSettingExpiresExistingUnpinnedItems() async throws {
        let directory = try TestDirectory()
        let repo = ClipboardIndex(directory: directory.root)
        _ = try repo.load()
        try repo.save([ClipItem(kind: .text, text: "old", date: .now.addingTimeInterval(-7200))])
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        #expect(store.items.count == 1)
        store.preferences.retention = .oneHour
        await store.waitForPendingChanges()
        #expect(store.items.isEmpty)
    }

    @Test func menuMetricsMigrateAndKeepOneVisible() throws {
        let name = "test." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("cpu", forKey: "menuBarMode")
        let settings = MenuBarPreferences(defaults: defaults)
        #expect(settings.metrics == [.cpu])
        settings.toggle(.cpu)
        #expect(settings.metrics == [.cpu])
        settings.toggle(.network)
        settings.toggle(.cpu)
        #expect(MenuBarPreferences(defaults: defaults).metrics == [.network])
        var sample = SystemSnapshot()
        sample.netDown = 12 * 1024 * 1024
        sample.netUp = 256 * 1024
        let text = MenuMetric.network.display(sample)
        #expect(text.contains("12M") && text.contains("256K"))
        for rate in [0.0, 0.1, 999, 1024, 1_234_567, 9.99e12, .infinity] {
            #expect(MenuMetric.rate(rate).count == 4)
        }
    }
}
