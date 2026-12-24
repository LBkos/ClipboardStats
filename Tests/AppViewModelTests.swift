import Foundation
import Observation
import Testing
@testable import ClipboardStats

@MainActor
struct AppViewModelTests {
    @Test func statusObservesEachFeatureWithoutForwardingPublishers() async {
        let app = AppViewModel(demo: true)
        for change in [
            { app.system.record(SystemSnapshot(cpuUsage: 0.75)) },
            { app.menuBar.toggle(.network) },
            { app.toggleRecording() }
        ] {
            await confirmation("Menu bar invalidated") { updated in
                withObservationTracking {
                    _ = app.status
                } onChange: {
                    updated()
                }
                change()
            }
        }
    }

    @Test func overlaysAreExclusiveAndEscapeClosesOnlyTheTopLayer() {
        let app = AppViewModel(demo: true)
        var dismissals = 0
        app.dismiss = { dismissals += 1 }

        app.showingSettings = true
        app.reviewStorage()
        #expect(app.selectedTab == .system)
        #expect(app.showingCleanup && !app.showingSettings)
        app.cleanup.open()
        app.showingSettings = true
        #expect(!app.showingCleanup && app.showingSettings)
        app.handleEscape()
        #expect(!app.showingSettings && dismissals == 0)
        app.handleEscape()
        #expect(dismissals == 1)
    }

    @Test func shortcutShowsClipboardAndCloseResetsSearch() {
        let app = AppViewModel(demo: true, tab: .system)
        var presentations = 0
        var dismissals = 0
        app.dismiss = { dismissals += 1 }
        let present = {
            presentations += 1
            app.panelWillOpen()
        }

        app.handleClipboardShortcut(panelVisible: false, showPanel: present)
        #expect(app.selectedTab == .clipboard && app.clipboardSession == 1)
        app.clipboard.query = "Swift"
        app.showingSettings = true
        app.handleClipboardShortcut(panelVisible: true, showPanel: present)
        #expect(!app.showingSettings && presentations == 1 && dismissals == 0)
        app.handleClipboardShortcut(panelVisible: true, showPanel: present)
        #expect(dismissals == 1)
        app.panelDidClose()
        #expect(app.clipboard.query.isEmpty)
        #expect(app.clipboard.search.sections?.isEmpty == false)
        app.stop()
    }

    @Test func statusUsesSelectedMetricsAndFixedWidth() {
        let app = AppViewModel(demo: true)
        let initial = app.status
        #expect(initial.title.contains("18%") && !initial.title.contains("↓"))
        app.system.record(SystemSnapshot(cpuUsage: 1))
        #expect(app.status.title.contains("100%"))
        #expect(app.status.widthSample == initial.widthSample)
        app.menuBar.toggle(.network)
        #expect(app.status.title.contains("↓") && app.status.title.contains("↑"))
        #expect(app.status.widthSample != initial.widthSample)
        app.toggleRecording()
        #expect(app.status.paused)
        app.toggleRecording()
        #expect(!app.status.paused)
    }
}
