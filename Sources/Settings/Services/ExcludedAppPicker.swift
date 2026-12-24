import AppKit
import UniformTypeIdentifiers

@MainActor
protocol ExcludedAppPicking {
    /// Returns nil for cancellation. Throws if the app has no readable bundle ID.
    func chooseBundleID() async throws -> String?
}

struct ExcludedAppPicker: ExcludedAppPicking {
    func chooseBundleID() async throws -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseDirectories = false
        panel.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        panel.prompt = "Exclude"
        guard await panel.begin() == .OK else { return nil }
        guard let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return id
    }
}
