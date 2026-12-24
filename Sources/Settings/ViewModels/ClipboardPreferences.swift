import Combine
import Foundation
import Observation

@MainActor
@Observable
final class ClipboardPreferences {
    typealias Retention = ClipboardRetention

    private enum Key {
        static let exclusions = "clipboard.excludedBundleIDs"
        static let pause = "clipboard.pausedUntil"
        static let retention = "clipboard.retentionSeconds"
    }

    private let defaults: UserDefaults?
    @ObservationIgnored private var resumeTimer: Timer?

    /// Capture rules change only after these values have been persisted.
    let changes = PassthroughSubject<Void, Never>()

    private(set) var excludedBundleIDs: [String]
    private(set) var pausedUntil: Date?
    var retention: Retention {
        didSet {
            guard oldValue != retention else { return }
            defaults?.set(retention.rawValue, forKey: Key.retention)
            changes.send()
        }
    }

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        excludedBundleIDs = defaults?.stringArray(forKey: Key.exclusions) ?? []
        retention = Retention(rawValue: defaults?.integer(forKey: Key.retention) ?? 0) ?? .off
        if let deadline = defaults?.object(forKey: Key.pause) as? Date, deadline > Date() {
            pausedUntil = deadline
            scheduleResume(at: deadline)
        }
    }

    isolated deinit { resumeTimer?.invalidate() }

    func isPaused(at date: Date) -> Bool {
        guard let pausedUntil else { return false }
        return date < pausedUntil
    }

    func pause(for seconds: TimeInterval) {
        guard seconds.isFinite, seconds > 0 else { return }
        let deadline = Date().addingTimeInterval(seconds)
        pausedUntil = deadline
        defaults?.set(deadline, forKey: Key.pause)
        scheduleResume(at: deadline)
        changes.send()
    }

    private func scheduleResume(at deadline: Date) {
        resumeTimer?.invalidate()
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pausedUntil == deadline else { return }
                self.resume()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        resumeTimer = timer
    }

    func resume() {
        guard pausedUntil != nil else { return }
        resumeTimer?.invalidate()
        resumeTimer = nil
        pausedUntil = nil
        defaults?.removeObject(forKey: Key.pause)
        changes.send()
    }

    func expirationCutoff(at date: Date) -> Date? {
        guard retention != .off else { return nil }
        return date.addingTimeInterval(-TimeInterval(retention.rawValue))
    }

    func allowsCapture(bundleID: String?, at date: Date) -> Bool {
        guard !isPaused(at: date) else { return false }
        guard !excludedBundleIDs.isEmpty else { return true }
        // When exclusions are enabled, an unidentified source may be private.
        guard let id = bundleID?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else { return false }
        return !isExcluded(id)
    }

    private func isExcluded(_ id: String) -> Bool {
        excludedBundleIDs.contains { $0.caseInsensitiveCompare(id) == .orderedSame }
    }

    @discardableResult
    func exclude(_ bundleID: String) -> Bool {
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        guard !id.isEmpty, parts.allSatisfy({ !$0.isEmpty }),
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) })
        else { return false }
        guard !isExcluded(id) else { return true }
        excludedBundleIDs = (excludedBundleIDs + [id]).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
        defaults?.set(excludedBundleIDs, forKey: Key.exclusions)
        changes.send()
        return true
    }

    func include(_ bundleID: String) {
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isExcluded(id) else { return }
        excludedBundleIDs.removeAll { $0.caseInsensitiveCompare(id) == .orderedSame }
        defaults?.set(excludedBundleIDs, forKey: Key.exclusions)
        changes.send()
    }
}
