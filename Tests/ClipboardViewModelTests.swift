import AppKit
import Testing
@testable import ClipboardStats

@MainActor
struct ClipboardViewModelTests {
    @Test func publishingChangesUpdatesCountsAndSearchSections() async throws {
        let directory = try TestDirectory()
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        store.addText("one", source: nil)
        store.addText("two", source: nil)
        await store.waitForPendingChanges()
        let item = try #require(store.items.first)
        #expect(store.pinnedCount == 0 && store.canClear)
        #expect(store.search.sections?.recent.count == 2)

        store.togglePin(item)
        store.clearUnpinned()
        await store.waitForPendingChanges()
        #expect(store.pinnedCount == 1 && !store.canClear)
        #expect(store.search.sections?.pinned.map(\.id) == [item.id])
        #expect(store.search.sections?.recent.isEmpty == true)

        store.query = "unmatched"
        let deadline = ContinuousClock.now + .seconds(5)
        while store.search.sections == nil {
            try #require(ContinuousClock.now < deadline)
            await Task.yield()
        }
        #expect(store.search.sections?.isEmpty == true)
        store.query = ""
        #expect(store.search.sections?.pinned.first?.id == item.id)
    }

    @Test func longTextsSharingAPrefixRemainDistinctAndRoundTrip() async throws {
        let directory = try TestDirectory()
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        let prefix = String(repeating: "a", count: 200_000)
        let first = prefix + " — конец 1"
        let second = prefix + " — конец 2"
        store.addText(first, source: nil)
        store.addText(second, source: nil)
        store.addText(first, source: nil)
        await store.waitForPendingChanges()
        let reopened = ClipboardViewModel(directory: directory.root, watch: false)
        #expect(reopened.items.map(\.text) == [first, second])
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let item = try #require(reopened.items.first)
        #expect(await reopened.copyForPaste(item, to: board))
        #expect(board.string(forType: .string) == first)
    }

    @Test func allPinnedHistoryStillRecordsNewCopiesAndPrunesOldestRecent() async throws {
        let directory = try TestDirectory()
        let repository = ClipboardIndex(directory: directory.root)
        _ = try repository.load()
        let pins = (0..<80).map { ClipItem(kind: .text, text: "pin-\($0)", pinned: true) }
        try repository.save(pins)
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        store.addText("new", source: nil)
        await store.waitForPendingChanges()
        #expect(store.items.first?.text == "new")
        #expect(store.items.filter(\.pinned).map(\.id) == pins.map(\.id))
        var items = store.items
        for i in 0..<80 {
            ClipboardHistory.Change.capture(ClipItem(kind: .text, text: "next-\(i)")).apply(to: &items)
        }
        #expect(items.count == 160)
        #expect(!items.contains { $0.text == "new" })
        #expect(items.filter(\.pinned).map(\.id) == pins.map(\.id))
        ClipboardHistory.Change.togglePin(pins[0].id).apply(to: &items)
        #expect(items.first?.id == pins[0].id && items.first?.pinned == false)
        #expect(items.count == 159)
    }

    @Test func pinnedImagesLeaveRoomForRecentImages() {
        let pinned = (0..<16).map { _ in ClipItem(kind: .image, pinned: true) }
        var items = pinned
        let recent = (0..<17).map { _ in ClipItem(kind: .image) }
        for item in recent { ClipboardHistory.Change.capture(item).apply(to: &items) }
        #expect(items.filter(\.pinned) == pinned)
        #expect(items.filter { !$0.pinned } == Array(recent.dropFirst().reversed()))
    }

    @Test func historyWritesDoNotBlockTheCallerAndPreserveOrdering() async throws {
        let directory = try TestDirectory()
        let queue = DispatchQueue(label: "test.history")
        let store = ClipboardViewModel(directory: directory.root, watch: false, historyQueue: queue)
        let gate = DispatchSemaphore(value: 0)
        queue.async {
            #expect(!Thread.isMainThread)
            #expect(gate.wait(timeout: .now() + 5) == .success)
        }
        store.addText("first", source: nil)
        store.addText("second", source: nil)
        #expect(store.items.isEmpty && !directory.exists("history.json"))
        gate.signal()
        await store.waitForPendingChanges()
        #expect(store.items.map(\.text) == ["second", "first"])
        let item = try #require(store.items.first)
        store.togglePin(item)
        store.addImage(Data("invalid".utf8), source: nil)
        store.clearUnpinned()
        store.addText("last", source: nil)
        await store.waitForPendingChanges()
        #expect(store.warning == nil)
        let reopened = ClipboardViewModel(directory: directory.root, watch: false)
        #expect(reopened.items.map(\.text) == ["last", "second"])
        #expect(reopened.items.last?.pinned == true)
    }

    @Test func shutdownDrainsPendingWritesAndResetInvalidatesPendingResults() async throws {
        let directory = try TestDirectory()
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        store.addText("save before quitting", source: nil)
        store.stop()
        let reopened = ClipboardViewModel(directory: directory.root, watch: false)
        #expect(reopened.items.first?.text == "save before quitting")
        reopened.addText("in flight", source: nil)
        try reopened.clearAll()
        await reopened.waitForPendingChanges()
        #expect(reopened.items.isEmpty)
        #expect(try ClipboardIndex(directory: directory.root).load().isEmpty)
    }

    @Test func missingOrInvalidPayloadNeverClearsPasteboard() async throws {
        let directory = try TestDirectory()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let file = try directory.file("document")
        let missing = directory.url("missing")
        let id = UUID()
        let image = ClipItem(id: id, kind: .image, imageFileName: "\(id.uuidString).png")
        let group = ClipItem(kind: .files, files: [file.path, missing.path])
        let repository = ClipboardIndex(directory: directory.root)
        _ = try repository.load()
        let png = try directory.file("images/\(id.uuidString).png")
        try repository.save([image, group])
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        board.clearContents()
        try #require(board.setString("keep", forType: .string))
        let count = board.changeCount
        #expect(!store.copy(ClipItem(kind: .text), to: board))
        #expect(!store.copy(ClipItem(kind: .files, files: []), to: board))
        #expect(await !store.copyForPaste(group, to: board))
        #expect(await !store.copyForPaste(image, to: board))
        try directory.manager.removeItem(at: png)
        #expect(await !store.copyForPaste(image, to: board))
        #expect(board.changeCount == count)
        #expect(board.string(forType: .string) == "keep")
        try directory.file("missing")
        #expect(await store.copyForPaste(group, to: board))
        let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        #expect(urls?.map(\.path) == [file.path, missing.path])
    }
}
