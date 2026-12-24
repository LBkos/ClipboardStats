import AppKit
import Combine

/// All NSPasteboard and NSWorkspace access stays on the main actor. Only
/// value snapshots of permitted captures are handed off to the repository.
@MainActor
final class PasteboardMonitor {
    private let preferences: ClipboardPreferences
    private var subscriptions = Set<AnyCancellable>()
    private var lastChangeCount = 0
    var onCapture: ((ClipboardHistory.Change) -> Void)?
    var onTick: ((Date) -> Void)?

    init(preferences: ClipboardPreferences) {
        self.preferences = preferences
    }

    func skipCurrentContents(of pasteboard: NSPasteboard) {
        lastChangeCount = pasteboard.changeCount
    }

    func start() {
        guard subscriptions.isEmpty else { return }
        // A user can copy and switch apps before the next polling tick.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didDeactivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] event in
                guard let self, !self.preferences.excludedBundleIDs.isEmpty else { return }
                let app = event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                if !self.preferences.allowsCapture(bundleID: app?.bundleIdentifier, at: Date()) {
                    self.skipCurrentContents(of: .general)
                }
            }.store(in: &subscriptions)
        Timer.publish(every: 0.7, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] now in self?.poll(.general, at: now) }
            .store(in: &subscriptions)
    }

    func stop() { subscriptions.removeAll() }

    func poll(_ pasteboard: NSPasteboard, at now: Date) {
        onTick?(now)
        let changeCount = pasteboard.changeCount
        // After sleep the polling timer can fire before the resume timer.
        // Consume that last private change without reading the payload.
        if preferences.pausedUntil != nil {
            lastChangeCount = changeCount
            if !preferences.isPaused(at: now) { preferences.resume() }
            return
        }
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount
        let source = NSWorkspace.shared.frontmostApplication
        capture(from: pasteboard, sourceID: source?.bundleIdentifier, sourceName: source?.localizedName)
    }

    func capture(from pasteboard: NSPasteboard, sourceID: String?, sourceName: String? = nil) {
        let now = Date()
        guard preferences.allowsCapture(bundleID: sourceID, at: now),
              let types = pasteboard.types else { return }
        if types.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) { return }
        if types.contains(NSPasteboard.PasteboardType("org.nspasteboard.TransientType")) { return }

        let origin = NSPasteboard.PasteboardType("org.nspasteboard.source")
        if types.contains(origin),
           !preferences.allowsCapture(bundleID: pasteboard.string(forType: origin), at: now) { return }
        if types.contains(.fileURL),
           let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            let item = ClipItem(kind: .files, files: urls.map(\.path),
                                appName: sourceName, appBundleID: sourceID)
            onCapture?(.capture(item))
            return
        }

        if let string = pasteboard.string(forType: .string),
           string.unicodeScalars.contains(where: { !CharacterSet.whitespacesAndNewlines.contains($0) }) {
            let item = ClipItem(kind: .text, text: string, appName: sourceName, appBundleID: sourceID)
            onCapture?(.capture(item))
            return
        }

        if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) {
            let item = ClipItem(kind: .image, appName: sourceName, appBundleID: sourceID)
            onCapture?(.capture(item, image: data))
        }
    }
}
