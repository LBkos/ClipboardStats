import AppKit
import Combine
import Observation
import OSLog

@MainActor
@Observable
final class ClipboardViewModel {
    private(set) var items: [ClipItem] = [] {
        didSet {
            itemsRevision += 1
            search.setItems(items)
        }
    }
    private(set) var itemsRevision = 0
    var pinnedCount: Int { items.count(where: \.pinned) }
    var canClear: Bool { items.contains { !$0.pinned } }
    private(set) var warning: String?
    var query = "" {
        didSet { search.setQuery(query) }
    }
    let search = ClipboardSearch()
    let preferences: ClipboardPreferences
    private static let log = Logger(subsystem: "local.pasteboard.app", category: "clipboard")
    private let repository: ClipboardRepository?
    private let monitor: PasteboardMonitor
    private let thumbnailCache = ThumbnailCache()
    @ObservationIgnored private var iconCache: [String: NSImage] = [:]
    @ObservationIgnored private var preferenceChanges: AnyCancellable?
    @ObservationIgnored private var nextExpirationCheck = Date.distantPast
    @ObservationIgnored private var historyLoaded = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var copyRequest = 0

    init(demo: Bool = false, directory: URL? = nil, watch: Bool = true,
         preferences: ClipboardPreferences? = nil,
         historyQueue: DispatchQueue = DispatchQueue(label: "pasteboard.history", qos: .userInitiated)) {
        let settings = preferences ?? ClipboardPreferences(defaults: demo || directory != nil ? nil : .standard)
        self.preferences = settings
        monitor = PasteboardMonitor(preferences: settings)
        if demo {
            repository = nil
            publishDemo()
            return
        }

        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory,
                                                         in: .userDomainMask)[0]
            .appendingPathComponent("Pasteboard", isDirectory: true)
        let repository = ClipboardRepository(directory: base, queue: historyQueue)
        self.repository = repository
        monitor.onCapture = { [weak self] change in self?.submit(change) }
        monitor.onTick = { [weak self] now in
            guard let self, now >= self.nextExpirationCheck else { return }
            self.expireHistory(at: now)
        }
        preferenceChanges = settings.changes.sink { [weak self] in
            guard let self else { return }
            // Never ingest a value left behind during a privacy pause.
            if watch { self.monitor.skipCurrentContents(of: .general) }
            self.expireHistory(at: Date())
        }

        let cutoff = settings.expirationCutoff(at: Date())
        if watch {
            monitor.skipCurrentContents(of: .general)
            repository.load(cutoff: cutoff) { [weak self] result in
                guard let self, self.generation == 0 else { return }
                self.didLoad(result)
                if self.historyLoaded { self.monitor.start() }
            }
        } else {
            didLoad(Result { try repository.loadSynchronously(cutoff: cutoff) })
        }
    }

    private func publishDemo() {
        items = ClipboardDemo.sampleItems(thumbnailCache: thumbnailCache)
    }

    private func didLoad(_ result: Result<ClipboardHistory.Snapshot, Error>) {
        switch result {
        case .success(let snapshot):
            historyLoaded = true
            publish(snapshot)
        case .failure(let error):
            Self.log.error("Clipboard history unavailable, code \((error as NSError).code)")
            warning = "History could not be loaded. Recording paused to protect your files. Restore the index and reopen Pasteboard."
        }
    }

    func stop() {
        monitor.stop()
        preferenceChanges = nil
        generation += 1
        cancelPendingCopy()
        repository?.drain()
    }

    func poll(_ pasteboard: NSPasteboard, at now: Date) {
        guard historyLoaded else { return }
        monitor.poll(pasteboard, at: now)
    }

    func capture(from pasteboard: NSPasteboard, sourceID: String?, sourceName: String? = nil) {
        guard historyLoaded else { return }
        monitor.capture(from: pasteboard, sourceID: sourceID, sourceName: sourceName)
    }

    func expireHistory(at date: Date) {
        nextExpirationCheck = date.addingTimeInterval(60)
        guard historyLoaded, let cutoff = preferences.expirationCutoff(at: date),
              items.contains(where: { !$0.pinned && $0.date < cutoff }) else { return }
        submit(.expire(before: cutoff))
    }

    func addText(_ text: String, source: String?, name: String? = nil) {
        guard historyLoaded, !text.isEmpty else { return }
        let item = ClipItem(kind: .text, text: text, appName: name, appBundleID: source)
        submit(.capture(item))
    }

    func addImage(_ data: Data, source: String?, name: String? = nil) {
        guard historyLoaded else { return }
        let item = ClipItem(kind: .image, appName: name, appBundleID: source)
        submit(.capture(item, image: data))
    }

    // MARK: - Mutating history

    func togglePin(_ item: ClipItem) { submit(.togglePin(item.id)) }
    func delete(_ item: ClipItem) { submit(.delete(item.id)) }
    func clearUnpinned() { submit(.clearUnpinned) }

    private func submit(_ change: ClipboardHistory.Change) {
        if case .capture(let item, _) = change,
           !preferences.allowsCapture(bundleID: item.appBundleID, at: Date()) { return }
        guard let repository else {
            change.apply(to: &items)
            return
        }
        guard historyLoaded else { return }
        let version = generation
        repository.commit(change) { [weak self] result in
            guard let self, self.generation == version else { return }
            switch result {
            case .success(let snapshot):
                self.publish(snapshot)
            case .failure(let error):
                Self.log.error("Clipboard update failed, code \((error as NSError).code)")
                self.warning = "History could not be saved. Check the copied data, free space and folder permissions."
            }
        }
    }

    private func publish(_ snapshot: ClipboardHistory.Snapshot) {
        let kept = Set(snapshot.items.map(\.id))
        for item in items where item.kind == .image && !kept.contains(item.id) {
            thumbnailCache.remove(item.id)
        }
        items = snapshot.items
        warning = snapshot.backupAvailable ? nil : "History saved, but the backup is unavailable."
    }

    func waitForPendingChanges() async {
        await repository?.waitForPendingChanges()
    }

    /// The CLI can reset the history even when neither index is readable.
    func clearAll() throws {
        guard let repository else { return }
        try repository.reset()
        generation += 1
        cancelPendingCopy()
        items.removeAll()
        thumbnailCache.removeAll()
    }

    // MARK: - Reading back

    func cancelPendingCopy() { copyRequest += 1 }

    /// Synchronous command-line helper. The popover uses copyForPaste instead.
    func copy(_ item: ClipItem, to destination: NSPasteboard? = nil) -> Bool {
        guard historyLoaded, let repository else { return false }
        do {
            let payload = try ClipboardCopy.prepare(item, images: repository.images)
            return write(payload, to: destination ?? .general)
        } catch {
            Self.log.error("Clipboard copy failed, code \((error as NSError).code)")
            return false
        }
    }

    func copyForPaste(_ item: ClipItem, to destination: NSPasteboard? = nil) async -> Bool {
        guard historyLoaded, let images = repository?.images else { return false }
        let pasteboard = destination ?? .general
        let changeCount = pasteboard.changeCount
        copyRequest += 1
        let request = copyRequest
        let payload: ClipboardCopy?
        do {
            payload = try await ClipboardCopy.prepareForPaste(item, images: images)
        } catch is CancellationError {
            return false
        } catch {
            Self.log.error("Clipboard copy failed, code \((error as NSError).code)")
            payload = nil
        }
        guard request == copyRequest, !Task.isCancelled,
              pasteboard.changeCount == changeCount, items.contains(where: { $0.id == item.id }) else {
            return false
        }
        guard let payload, write(payload, to: pasteboard) else {
            warning = "This item is unavailable. Check that the original files still exist."
            return false
        }
        return true
    }

    private func write(_ payload: ClipboardCopy, to pasteboard: NSPasteboard) -> Bool {
        let success = payload.write(to: pasteboard)
        monitor.skipCurrentContents(of: pasteboard)
        return success
    }

    // MARK: - Assets

    func icon(for item: ClipItem) -> NSImage? {
        guard let bundleID = item.appBundleID else { return nil }
        if let cached = iconCache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 32, height: 32)
        iconCache[bundleID] = icon
        return icon
    }

    func thumbnailImage(for item: ClipItem) async -> NSImage? {
        await thumbnailCache.image(for: item, directory: repository?.images)
    }

    func fullImage(for item: ClipItem) async -> NSImage? {
        guard let repository else { return await thumbnailImage(for: item) }
        do {
            let bitmap = try await ClipboardImages.fullImage(for: item, in: repository.images)
            guard !Task.isCancelled, items.contains(where: { $0.id == item.id }) else { return nil }
            return NSImage(cgImage: bitmap, size: .zero)
        } catch is CancellationError {
            return nil
        } catch {
            Self.log.error("Image preview failed, code \((error as NSError).code)")
            return nil
        }
    }
}
