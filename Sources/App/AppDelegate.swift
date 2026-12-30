import AppKit
import Observation
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let statusFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    private let model: AppViewModel
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var observation: Task<Void, Never>?
    private var lastPopoverClose = Date.distantPast

    override init() {
        model = AppViewModel(demo: CommandLine.arguments.contains("--demo"))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if CommandLine.arguments.contains("--light") {
            NSApp.appearance = NSAppearance(named: .aqua)
        }
        configureStatusItem()
        configurePopover()
        model.dismiss = { [weak self] in self?.closePopover(returnFocus: true) }
        if !model.isDemo {
            if Bundle.main.bundleURL.pathExtension == "app" { model.updates.start() }
            model.systemPreferences.start { [weak self] in
                guard let self, NSApp.modalWindow == nil else { return }
                self.model.handleClipboardShortcut(panelVisible: self.popover.isShown,
                                                   showPanel: self.showPopover)
            }
        }
        observePresentation()

        if !model.isDemo && !UserDefaults.standard.bool(forKey: "hasLaunchedBefore") {
            UserDefaults.standard.set(true, forKey: "hasLaunchedBefore")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.showPopover()
            }
        }

        // Debug/screenshot helpers: open the popover on launch.
        let wantsPopover = CommandLine.arguments.contains("--show")
            || CommandLine.arguments.contains("--show-system")
            || CommandLine.arguments.contains("--show-cleanup")
        if CommandLine.arguments.contains("--show-system") {
            model.selectedTab = .system
        }
        if CommandLine.arguments.contains("--show-cleanup") {
            model.reviewStorage()
        }
        if wantsPopover {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.showPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        observation?.cancel()
        model.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: - Status item

    private func observePresentation() {
        let normalBehavior = popover.behavior
        let changes = Observations { [model] in (model.status, model.showingSettings) }
        observation = Task { [weak self] in
            for await (content, settings) in changes {
                guard let self, !Task.isCancelled else { return }
                let behavior: NSPopover.Behavior = settings ? .applicationDefined : normalBehavior
                if self.popover.behavior != behavior { self.popover.behavior = behavior }
                self.updateStatusItem(content)
            }
        }
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }

        let image = NSImage(systemSymbolName: "doc.on.clipboard",
                            accessibilityDescription: "Pasteboard")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageLeading
        button.imageScaling = .scaleProportionallyDown
        button.imageHugsTitle = true
        button.font = statusFont
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "Pasteboard"

        updateStatusItem(model.status)
    }

    private var showingPause = false

    private func updateStatusItem(_ content: MenuBarContent) {
        guard let button = statusItem?.button else { return }
        let paused = content.paused
        if showingPause != paused {
            showingPause = paused
            button.image = NSImage(systemSymbolName: paused ? "pause.circle" : "doc.on.clipboard",
                                   accessibilityDescription: paused ? "Recording paused" : "Pasteboard")
            button.image?.isTemplate = true
        }

        button.attributedTitle = NSAttributedString(
            string: content.title,
            attributes: [.font: statusFont, .foregroundColor: NSColor.labelColor]
        )
        button.toolTip = content.toolTip

        let sample = content.widthSample
        let textWidth = (sample as NSString).size(withAttributes: [.font: statusFont]).width
        let imageWidth = statusItem?.button?.image?.size.width ?? 16
        let desiredLength = ceil(textWidth + imageWidth + 14)
        if abs(statusItem.length - desiredLength) > 0.5 {
            statusItem.length = desiredLength
        }
    }

    @objc private func statusItemClicked() {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    // MARK: - Popover

    private func configurePopover() {
        popover.behavior = (CommandLine.arguments.contains("--show")
            || CommandLine.arguments.contains("--show-system")
            || CommandLine.arguments.contains("--show-cleanup")) ? .applicationDefined : .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 400, height: 600)

        let root = RootView(quit: { NSApp.terminate(nil) }, openActivityMonitor: {
            let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
            NSWorkspace.shared.open(url)
        })
        .environment(model)
        .environment(model.clipboard)
        popover.contentViewController = NSHostingController(rootView: root)
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover(returnFocus: false)
            return
        }
        if Date().timeIntervalSince(lastPopoverClose) < 0.25 { return }
        showPopover()
    }

    private func showPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        model.panelWillOpen()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover(returnFocus: Bool) {
        popover.performClose(nil)
        if returnFocus {
            DispatchQueue.main.async {
                NSApp.hide(nil)
            }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        lastPopoverClose = Date()
        model.panelDidClose()
    }

    // MARK: - Menu

    private func showContextMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false

        let header = NSMenuItem(title: "Menu bar shows", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for metric in MenuMetric.allCases {
            let item = NSMenuItem(title: metric.rawValue, action: #selector(toggleMetric(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = metric.rawValue
            item.state = model.menuBar.metrics.contains(metric) ? .on : .off
            item.isEnabled = model.menuBar.metrics != [metric]
            menu.addItem(item)
        }

        menu.addItem(.separator())
        if !model.isDemo {
            let paused = model.clipboard.preferences.isPaused(at: Date())
            let pause = NSMenuItem(title: paused ? "Resume Recording" : "Pause Recording for 15 Minutes",
                                   action: #selector(toggleRecording), keyEquivalent: "")
            pause.target = self
            menu.addItem(pause)
        }
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        if !model.isDemo {
            let updates = NSMenuItem(title: model.updates.actionTitle,
                                     action: #selector(checkForUpdates), keyEquivalent: "")
            updates.target = self
            updates.isEnabled = model.updates.canCheck
            menu.addItem(updates)
        }

        let about = NSMenuItem(title: "About Pasteboard",
                               action: #selector(showAbout),
                               keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let quit = NSMenuItem(title: "Quit Pasteboard",
                              action: #selector(quit),
                              keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.popUp(positioning: nil,
                   at: NSPoint(x: 0, y: button.bounds.height + 5),
                   in: button)
    }

    @objc private func toggleMetric(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let metric = MenuMetric(rawValue: raw) else { return }
        model.menuBar.toggle(metric)
    }

    @objc private func toggleRecording() {
        model.toggleRecording()
    }

    @objc private func showSettings() {
        model.showingSettings = true
        showPopover()
    }

    @objc private func checkForUpdates() {
        model.updates.check()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Pasteboard",
            .credits: NSAttributedString(
                string: "Clipboard history & system monitor\nBuilt locally with DeepSeek Harness"
            )
        ])
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
