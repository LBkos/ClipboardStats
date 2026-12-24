import Foundation
import Observation

/// Edits live only while Settings is open. Accepted IDs go to the shared capture rules.
@MainActor
@Observable
final class SettingsViewModel {
    private let picker: any ExcludedAppPicking
    private(set) var isChoosingApp = false
    private(set) var message: String?
    var bundleID = "" {
        didSet { message = nil }
    }

    init(picker: any ExcludedAppPicking = ExcludedAppPicker()) {
        self.picker = picker
    }

    var canAddExclusion: Bool {
        !bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isChoosingApp
    }

    func addExclusion(to preferences: ClipboardPreferences) {
        guard canAddExclusion else { return }
        guard preferences.exclude(bundleID) else {
            message = "Enter a bundle ID such as com.apple.Safari."
            return
        }
        bundleID = ""
    }

    func chooseApp(for preferences: ClipboardPreferences) async {
        guard !isChoosingApp else { return }
        isChoosingApp = true
        defer { isChoosingApp = false }
        do {
            guard let id = try await picker.chooseBundleID() else { return }
            guard preferences.exclude(id) else { throw CocoaError(.fileReadCorruptFile) }
            message = nil
        } catch {
            message = "Could not read the app’s bundle ID. Enter it manually."
        }
    }
}
