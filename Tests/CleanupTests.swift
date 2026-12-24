import Foundation
import Testing
@testable import ClipboardStats

struct CleanupTests {
    @MainActor private func waitUntilIdle(_ cleaner: CleanupViewModel) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while cleaner.isScanning || cleaner.isCleaning {
            try #require(ContinuousClock.now < deadline)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test @MainActor func confirmationUsesTheDisplayedScanAndRescansAfterward() async throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/app/original")
        try dir.file("Library/Caches/Homebrew/package")
        let cleaner = CleanupViewModel(demo: false, home: dir.root, temporaryDirectory: dir.url("tmp"))
        cleaner.confirmDeletion()
        #expect(!cleaner.isCleaning)
        cleaner.open()
        try await waitUntilIdle(cleaner)
        let reviewed = cleaner.selectedTotal
        #expect(reviewed > 0)
        cleaner.confirmDeletion()
        #expect(!cleaner.isCleaning)
        cleaner.requestCleanup()
        #expect(cleaner.isConfirming)
        cleaner.setAll(true)
        cleaner.toggle("caches")
        cleaner.rescan()
        #expect(cleaner.selectedTotal == reviewed)
        #expect(cleaner.isConfirming && !cleaner.isScanning)
        try dir.file("Library/Caches/app/late")
        cleaner.confirmDeletion()
        try await waitUntilIdle(cleaner)
        #expect(cleaner.lastFreed == reviewed)
        #expect(!dir.exists("Library/Caches/app/original"))
        #expect(dir.exists("Library/Caches/app/late"))
        #expect(dir.exists("Library/Caches/Homebrew/package"))
        #expect(cleaner.selectedTotal > 0)
    }

    @Test @MainActor func cancellationAndEmptySelectionCannotDelete() async throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/file")
        let cleaner = CleanupViewModel(demo: false, home: dir.root, temporaryDirectory: dir.url("tmp"))
        cleaner.open()
        cleaner.requestCleanup()
        #expect(cleaner.isScanning && !cleaner.isConfirming)
        try await waitUntilIdle(cleaner)
        cleaner.requestCleanup()
        #expect(cleaner.isConfirming)
        cleaner.cancelConfirmation()
        cleaner.confirmDeletion()
        #expect(!cleaner.isConfirming && !cleaner.isCleaning)
        cleaner.setAll(false)
        cleaner.requestCleanup()
        #expect(!cleaner.isConfirming && cleaner.selectedTotal == 0)
        cleaner.setAll(true)
        cleaner.requestCleanup()
        cleaner.close()
        cleaner.confirmDeletion()
        #expect(!cleaner.isCleaning && !cleaner.isConfirming)
        #expect(cleaner.categories.isEmpty)
        #expect(dir.exists("Library/Caches/file"))
    }

    @Test @MainActor func manualRescanKeepsChoicesAndNewSessionRestoresSafeDefaults() async throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/Homebrew/package")
        let cleaner = CleanupViewModel(demo: false, home: dir.root, temporaryDirectory: dir.url("tmp"))
        cleaner.open()
        try await waitUntilIdle(cleaner)
        #expect(cleaner.selectedTotal == 0)
        cleaner.toggle("packageCaches")
        cleaner.toggle("caches")
        cleaner.rescan()
        try await waitUntilIdle(cleaner)
        #expect(cleaner.categories.filter(\.selected).map(\.id) == ["packageCaches"])
        cleaner.close()
        try dir.file("Library/Logs/new.log")
        cleaner.open()
        try await waitUntilIdle(cleaner)
        #expect(cleaner.categories.filter(\.selected).map(\.id) == ["caches", "logs"])
        #expect(dir.exists("Library/Caches/Homebrew/package"))
    }

    @Test @MainActor func immediateCloseCancelsScanAndAllowsFreshReview() async throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/file")
        let cleaner = CleanupViewModel(demo: false, home: dir.root, temporaryDirectory: dir.url("tmp"))
        cleaner.open()
        cleaner.close()
        #expect(!cleaner.isScanning && cleaner.categories.isEmpty)
        try dir.file("Library/Logs/new.log")
        cleaner.open()
        try await waitUntilIdle(cleaner)
        #expect(cleaner.categories.map(\.id) == ["caches", "logs"])
    }

    @Test(arguments: [true, false]) @MainActor
    func reopeningDuringOrAfterBackgroundDeletionPreservesOneResult(reopenImmediately: Bool) async throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/Homebrew/package")
        try dir.file("Library/Caches/app")
        let cleaner = CleanupViewModel(demo: false, home: dir.root, temporaryDirectory: dir.url("tmp"))
        cleaner.open()
        try await waitUntilIdle(cleaner)
        cleaner.toggle("caches")
        cleaner.toggle("packageCaches")
        let approved = cleaner.selectedTotal
        cleaner.requestCleanup()
        cleaner.confirmDeletion()
        cleaner.close()
        #expect(cleaner.isCleaning)
        if !reopenImmediately {
            try await waitUntilIdle(cleaner)
            #expect(cleaner.categories.isEmpty)
        }
        cleaner.open()
        cleaner.confirmDeletion()
        try await waitUntilIdle(cleaner)
        #expect(cleaner.lastFreed == approved && cleaner.lastFailures == 0)
        #expect(cleaner.categories.filter(\.selected).map(\.id) == ["packageCaches"])
        #expect(!dir.exists("Library/Caches/Homebrew/package") && dir.exists("Library/Caches/app"))
        cleaner.close()
        #expect(cleaner.lastFreed == nil)
    }

    @Test func catalogAndDefaultExclusions() {
        #expect(runCleanupSelfTest())
    }

    @Test func onlyReviewedUnchangedFilesAreDeleted() throws {
        let dir = try TestDirectory()
        let prefix = "Library/Caches/app/"
        try dir.file(prefix + "original")
        let modified = try dir.file(prefix + "modified")
        try dir.file(prefix + "replaced")
        let plan = CleanupEngine.scan(try dir.target("caches"))
        #expect(plan.size > 0)

        try dir.file(prefix + "new")
        try dir.file(prefix + "replaced", value: 66)
        try dir.manager.setAttributes([.modificationDate: Date(timeIntervalSince1970: 42)],
                                      ofItemAtPath: modified.path)
        let result = CleanupEngine.clean(plan)
        #expect(result.failures == 2)
        #expect(result.freed > 0 && result.freed < plan.size)
        #expect(!dir.exists(prefix + "original"))
        #expect(dir.exists(prefix + "new"))
        #expect(dir.exists(prefix + "modified"))
        #expect(dir.exists(prefix + "replaced"))
    }

    @Test func fileOpenedAfterReviewIsSkipped() throws {
        let dir = try TestDirectory()
        let file = try dir.file("Library/Logs/open.log")
        let plan = CleanupEngine.scan(try dir.target("logs"))
        let handle = try FileHandle(forWritingTo: file)
        let result = CleanupEngine.clean(plan)
        #expect(result.failures == 1)
        #expect(result.freed == 0)
        #expect(dir.exists("Library/Logs/open.log"))
        try handle.close()
        #expect(CleanupEngine.clean(plan).freed > 0)
    }

    @Test func newTempDirectoriesSurviveAndFilesDoNotAgeIntoPlan() throws {
        let dir = try TestDirectory()
        let file = try dir.file("tmp/notYetOld")
        try dir.manager.createDirectory(at: dir.url("tmp/empty"), withIntermediateDirectories: false)
        let target = try dir.target("temporary")
        let plan = CleanupEngine.scan(target)
        #expect(plan.size == 0)
        try dir.manager.setAttributes([.modificationDate: Date(timeIntervalSince1970: 42)],
                                      ofItemAtPath: file.path)
        #expect(CleanupEngine.clean(plan).freed == 0)
        #expect(dir.exists("tmp/notYetOld"))
        #expect(CleanupEngine.clean(CleanupEngine.scan(target)).freed > 0)
        #expect(dir.exists("tmp/empty"))
    }

    @Test func symlinksAndHardLinksAreNeverCandidates() throws {
        let dir = try TestDirectory()
        let doc = try dir.file("Documents/data")
        try dir.manager.createDirectory(at: dir.url("Library/Caches"), withIntermediateDirectories: true)
        try dir.manager.createSymbolicLink(at: dir.url("Library/Logs"), withDestinationURL: dir.url("Documents"))
        try dir.manager.createSymbolicLink(at: dir.url("Library/Caches/link"), withDestinationURL: doc)
        try dir.manager.linkItem(at: doc, to: dir.url("Library/Caches/other"))
        let logs = CleanupEngine.scan(try dir.target("logs"))
        let caches = CleanupEngine.scan(try dir.target("caches"))
        #expect(logs.size == 0)
        #expect(caches.size == 0)
        #expect(CleanupEngine.clean(logs).failures == 0)
        #expect(CleanupEngine.clean(caches).failures == 0)
        #expect(dir.exists("Documents/data"))
        #expect(dir.exists("Library/Caches/other"))
        #expect(dir.exists("Library/Caches/link"))
    }

    @Test func movedDirectoryCannotBeFollowedThroughLink() throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/app/data")
        let plan = CleanupEngine.scan(try dir.target("caches"))
        let original = dir.url("Library/Caches/app")
        try dir.manager.moveItem(at: original, to: dir.url("Documents"))
        try dir.manager.createSymbolicLink(at: original, withDestinationURL: dir.url("Documents"))
        #expect(CleanupEngine.clean(plan).failures == 1)
        #expect(dir.exists("Documents/data"))
    }

    @Test @MainActor func demoHasNoFilesystemTargets() throws {
        let dir = try TestDirectory()
        try dir.file("Library/Caches/file")
        let cleaner = CleanupViewModel(demo: true, home: dir.root, temporaryDirectory: dir.url("tmp"))
        cleaner.open()
        cleaner.setAll(true)
        #expect(cleaner.selectedTotal > 0)
        #expect(cleaner.categories.allSatisfy { $0.target.urls.isEmpty })
        cleaner.requestCleanup()
        #expect(!cleaner.isConfirming)
        cleaner.confirmDeletion()
        #expect(!cleaner.isScanning && !cleaner.isCleaning)
        #expect(dir.exists("Library/Caches/file"))
    }

    @Test @MainActor func appDemoKeepsCleanupAndClipboardIsolated() throws {
        let dir = try TestDirectory()
        let model = AppViewModel(demo: true)
        #expect(model.cleanup.isDemo)
        let demo = ClipboardViewModel(demo: model.isDemo, directory: dir.root)
        let sample = try #require(demo.items.first)
        #expect(!demo.copy(sample))
        demo.togglePin(sample)
        demo.clearUnpinned()
        #expect(!dir.exists("history.json") && !dir.exists("images"))
    }
}
