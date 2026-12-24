import Combine
import Foundation
import Testing
@testable import ClipboardStats

/// Keep even the persistence tests out of the user's preferences domains.
private final class InMemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func integer(forKey key: String) -> Int { values[key] as? Int ?? 0 }
    override func stringArray(forKey key: String) -> [String]? { values[key] as? [String] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Int, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values.removeValue(forKey: key) }
}

@MainActor
struct ClipboardPreferencesTests {
    private struct AppPickerStub: ExcludedAppPicking {
        let selection: String?

        func chooseBundleID() async throws -> String? { selection }
    }

    @Test func settingsOnlyApplyValidExclusionDrafts() {
        let preferences = ClipboardPreferences(defaults: nil)
        let settings = SettingsViewModel()
        #expect(!settings.canAddExclusion)
        settings.bundleID = "bad id"
        settings.addExclusion(to: preferences)
        #expect(settings.message != nil && preferences.excludedBundleIDs.isEmpty)
        settings.bundleID = "  com.example.Private  "
        #expect(settings.message == nil && settings.canAddExclusion)
        settings.addExclusion(to: preferences)
        #expect(preferences.excludedBundleIDs == ["com.example.Private"])
        #expect(settings.bundleID.isEmpty && !settings.canAddExclusion)
    }

    @Test func appPickerHandlesCancelAndInvalidSelections() async {
        let preferences = ClipboardPreferences(defaults: nil)
        let cancelled = SettingsViewModel(picker: AppPickerStub(selection: nil))
        await cancelled.chooseApp(for: preferences)
        #expect(cancelled.message == nil && !cancelled.isChoosingApp)
        let invalid = SettingsViewModel(picker: AppPickerStub(selection: "com..example"))
        await invalid.chooseApp(for: preferences)
        #expect(invalid.message != nil && !invalid.isChoosingApp)
        #expect(preferences.excludedBundleIDs.isEmpty)
        let selected = SettingsViewModel(picker: AppPickerStub(selection: "com.example.Private"))
        await selected.chooseApp(for: preferences)
        #expect(preferences.excludedBundleIDs == ["com.example.Private"])
        #expect(selected.message == nil && !selected.isChoosingApp)
    }

    @Test func exclusionsAreCaseInsensitiveAndIgnoreDuplicates() {
        let preferences = ClipboardPreferences(defaults: nil)
        #expect(preferences.allowsCapture(bundleID: nil, at: .now))
        #expect(preferences.exclude("  com.example.Private\n"))
        #expect(preferences.exclude("COM.EXAMPLE.PRIVATE"))
        #expect(preferences.excludedBundleIDs == ["com.example.Private"])
        #expect(!preferences.allowsCapture(bundleID: "com.example.private", at: .now))
        #expect(!preferences.allowsCapture(bundleID: "  com.example.Private ", at: .now))
        #expect(!preferences.allowsCapture(bundleID: " ", at: .now))
        #expect(!preferences.allowsCapture(bundleID: nil, at: .now))
        #expect(preferences.allowsCapture(bundleID: "com.example.PrivateBeta", at: .now))
        preferences.include("com.example.private")
        #expect(preferences.allowsCapture(bundleID: "com.example.Private", at: .now))
        #expect(preferences.allowsCapture(bundleID: nil, at: .now))
    }

    @Test func invalidExclusionsDoNotAffectRecording() {
        let preferences = ClipboardPreferences(defaults: nil)
        for id in ["", "  ", "com..app", ".app", "com.example.", "not an ID", "/Applications/Test.app"] {
            #expect(!preferences.exclude(id))
        }
        #expect(preferences.excludedBundleIDs.isEmpty)
    }

    @Test func pauseExpiresAtDeadlineAndCanBeEndedEarly() throws {
        let preferences = ClipboardPreferences(defaults: nil)
        preferences.exclude("com.example.private")
        preferences.pause(for: 60)
        let deadline = try #require(preferences.pausedUntil)
        #expect(!preferences.allowsCapture(bundleID: "com.example.other", at: deadline.addingTimeInterval(-1)))
        #expect(preferences.allowsCapture(bundleID: "com.example.other", at: deadline))
        #expect(!preferences.allowsCapture(bundleID: "com.example.private", at: deadline))
        preferences.resume()
        #expect(!preferences.isPaused(at: .now))
        #expect(preferences.pausedUntil == nil)
        #expect(!preferences.allowsCapture(bundleID: "com.example.private", at: .now))
    }

    @Test func automaticDeletionIsOptInAndUsesElapsedTime() {
        let preferences = ClipboardPreferences(defaults: nil)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(preferences.expirationCutoff(at: now) == nil)
        let cases: [(ClipboardPreferences.Retention, TimeInterval)] = [
            (.oneHour, 3600), (.oneDay, 86400), (.oneWeek, 7 * 86400), (.oneMonth, 30 * 86400)
        ]
        for (retention, seconds) in cases {
            preferences.retention = retention
            #expect(preferences.expirationCutoff(at: now) == now.addingTimeInterval(-seconds))
        }
        preferences.retention = .off
        #expect(preferences.expirationCutoff(at: now) == nil)
    }

    @Test func changesPersistBeforeObserversRunAndDemoStaysIsolated() {
        let defaults = InMemoryDefaults()
        let preferences = ClipboardPreferences(defaults: defaults)
        var notifications = 0
        let observation = preferences.changes.sink {
            let restored = ClipboardPreferences(defaults: defaults)
            #expect(restored.excludedBundleIDs == preferences.excludedBundleIDs)
            #expect(restored.pausedUntil == preferences.pausedUntil)
            #expect(restored.retention == preferences.retention)
            notifications += 1
        }
        defer { observation.cancel() }
        preferences.exclude("com.example.private")
        preferences.exclude("com.example.private")
        preferences.retention = .oneWeek
        preferences.pause(for: 600)
        #expect(notifications == 3)
        let demo = ClipboardPreferences(defaults: nil)
        #expect(demo.excludedBundleIDs.isEmpty && demo.pausedUntil == nil && demo.retention == .off)
        preferences.resume()
        preferences.include("com.example.private")
        preferences.retention = .off
        #expect(notifications == 6)
    }
}
