import Foundation
import Observation

/// Owns the feature view models for the lifetime of the menu bar application.
/// A single destination prevents Settings and Cleanup from overlapping.
@MainActor
@Observable
final class AppViewModel {
    enum Tab: String { case clipboard, system }
    private enum Overlay { case settings, cleanup }

    let isDemo: Bool
    let clipboard: ClipboardViewModel
    let system: SystemViewModel
    let menuBar: MenuBarPreferences
    let systemPreferences = SystemPreferences()
    let updates = UpdateViewModel()
    let cleanup: CleanupViewModel

    var selectedTab: Tab
    private var overlay: Overlay?
    private(set) var clipboardSession = 0
    @ObservationIgnored var dismiss: () -> Void = {}

    init(demo: Bool = false, tab: Tab = .clipboard) {
        isDemo = demo
        selectedTab = tab
        clipboard = ClipboardViewModel(demo: demo)
        system = SystemViewModel(demo: demo)
        cleanup = CleanupViewModel(demo: demo)
        menuBar = MenuBarPreferences(defaults: demo ? nil : .standard)
    }

    var showingSettings: Bool {
        get { overlay == .settings }
        set {
            if newValue {
                closeOverlay()
                clipboard.cancelPendingCopy()
                overlay = .settings
            } else if showingSettings {
                overlay = nil
            }
        }
    }

    var showingCleanup: Bool { overlay == .cleanup }

    var status: MenuBarContent {
        MenuBarContent(metrics: menuBar.metrics, snapshot: system.snapshot,
                       paused: clipboard.preferences.isPaused(at: Date()))
    }

    func reviewStorage() {
        selectedTab = .system
        overlay = .cleanup
    }

    func closeOverlay() {
        if showingCleanup { cleanup.close() }
        overlay = nil
    }

    func handleEscape() {
        if showingCleanup && cleanup.isConfirming {
            cleanup.cancelConfirmation()
        } else if overlay != nil {
            closeOverlay()
        } else {
            dismiss()
        }
    }

    func handleClipboardShortcut(panelVisible: Bool, showPanel: () -> Void) {
        if panelVisible && selectedTab == .clipboard && overlay == nil {
            dismiss()
            return
        }
        closeOverlay()
        selectedTab = .clipboard
        if !panelVisible { showPanel() }
    }

    func panelWillOpen() { clipboardSession += 1 }

    func panelDidClose() {
        clipboard.cancelPendingCopy()
        clipboard.query = ""
        closeOverlay()
    }

    func toggleRecording() {
        let preferences = clipboard.preferences
        if preferences.isPaused(at: Date()) {
            preferences.resume()
        } else {
            preferences.pause(for: 15 * 60)
        }
    }

    func stop() {
        closeOverlay()
        systemPreferences.stop()
        system.stop()
        clipboard.stop()
    }
}
