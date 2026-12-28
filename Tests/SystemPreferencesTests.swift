import Carbon.HIToolbox
import Foundation
import ServiceManagement
import Testing
@testable import ClipboardStats

@MainActor
private final class FakeShortcuts: ClipboardShortcutRegistering {
    var registered: [ClipboardShortcut] = []
    var callbacksRemoved = 0
    var callback: (() -> Void)?
    var taken: ClipboardShortcut?

    func register(_ shortcut: ClipboardShortcut, action: @escaping () -> Void) throws {
        if taken == shortcut {
            throw ShortcutRegistrationError.inUse
        }
        registered.append(shortcut)
        callback = action
    }

    func unregister() {
        callbacksRemoved += 1
        callback = nil
    }
}

@MainActor
private final class FakeLoginItem: LoginItemManaging {
    var requests: [Bool] = []
    var settingsOpens = 0
    var statusReads = 0
    var current: SMAppService.Status = .notRegistered
    var shouldFail = false

    var status: SMAppService.Status {
        statusReads += 1
        return current
    }

    func setEnabled(_ enabled: Bool) throws {
        requests.append(enabled)
        if shouldFail { throw CocoaError(.fileWriteNoPermission) }
        current = enabled ? .requiresApproval : .notRegistered
    }

    func openSettings() { settingsOpens += 1 }
}

@MainActor
struct SystemPreferencesTests {
    private func withPreferences(_ test: (SystemPreferences, FakeShortcuts, FakeLoginItem) -> Void) throws {
        let suite = "ClipboardTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let shortcuts = FakeShortcuts()
        let login = FakeLoginItem()
        let prefs = SystemPreferences(shortcuts: shortcuts, login: login, defaults: defaults)
        defer { prefs.stop() }
        test(prefs, shortcuts, login)
    }

    @Test func noSystemAccessBeforeStartOrAfterStop() throws {
        try withPreferences { prefs, shortcuts, login in
            prefs.selectShortcut(.commandOptionV)
            prefs.setLoginEnabled(true)
            prefs.refreshLoginStatus()
            prefs.openLoginSettings()
            prefs.stop()
            #expect(shortcuts.registered.isEmpty && shortcuts.callbacksRemoved == 0)
            #expect(login.statusReads == 0 && login.requests.isEmpty && login.settingsOpens == 0)

            var presses = 0
            prefs.start { presses += 1 }
            prefs.start { presses += 100 }
            shortcuts.callback?()
            #expect(presses == 1)
            #expect(shortcuts.registered == [.commandShiftV])
            #expect(login.requests.isEmpty)
            prefs.stop()
            prefs.stop()
            prefs.selectShortcut(.commandOptionV)
            prefs.setLoginEnabled(true)
            #expect(shortcuts.callback == nil && shortcuts.callbacksRemoved == 1)
            #expect(login.requests.isEmpty)
        }
    }

    @Test func optionVUsesOnlyOptionAndRestoresTheClipboardAction() throws {
        #expect(ClipboardShortcut.optionV.modifiers == UInt32(optionKey))
        #expect(ClipboardShortcut.optionV.title == "⌥V")
        try withPreferences { prefs, shortcuts, _ in
            var presses = 0
            prefs.start { presses += 1 }
            prefs.selectShortcut(.optionV)
            shortcuts.callback?()
            prefs.stop()
            prefs.start { presses += 1 }
            #expect(prefs.shortcut == .optionV)
            #expect(shortcuts.registered == [.commandShiftV, .optionV, .optionV])
            shortcuts.callback?()
            #expect(presses == 2)
        }
    }

    @Test func changesPersistAndConflictsKeepTheWorkingShortcut() throws {
        try withPreferences { prefs, shortcuts, _ in
            prefs.start {}
            prefs.selectShortcut(.commandOptionV)
            shortcuts.taken = .controlOptionV
            prefs.selectShortcut(.controlOptionV)
            #expect(prefs.shortcutError != nil)
            #expect(prefs.shortcut == .commandOptionV)
            #expect(shortcuts.callback != nil)
            prefs.stop()
            prefs.start {}
            #expect(prefs.shortcut == .commandOptionV && prefs.shortcutError == nil)
            prefs.selectShortcut(.off)
            #expect(shortcuts.callback == nil)
            prefs.stop()
            prefs.start {}
            #expect(prefs.shortcut == .off && shortcuts.callback == nil)
        }
    }

    @Test func startupConflictLeavesShortcutInactiveUntilAFreeChoice() throws {
        try withPreferences { prefs, shortcuts, _ in
            shortcuts.taken = .commandShiftV
            prefs.start {}
            #expect(prefs.shortcut == .off && prefs.shortcutError != nil)
            prefs.selectShortcut(.controlOptionV)
            #expect(prefs.shortcut == .controlOptionV && prefs.shortcutError == nil)
        }
    }

    @Test func launchAtLoginReflectsSystemApprovalAndErrors() throws {
        try withPreferences { prefs, _, login in
            prefs.start {}
            prefs.setLoginEnabled(true)
            #expect(prefs.loginStatus == .requiresApproval && prefs.loginRequested)
            prefs.openLoginSettings()
            #expect(login.settingsOpens == 1)
            login.current = .enabled
            prefs.refreshLoginStatus()
            #expect(prefs.loginStatus == .enabled)
            prefs.setLoginEnabled(true)
            #expect(login.requests == [true])
            login.shouldFail = true
            prefs.setLoginEnabled(false)
            #expect(prefs.loginRequested && prefs.loginError != nil)
            login.shouldFail = false
            prefs.setLoginEnabled(false)
            #expect(!prefs.loginRequested && prefs.loginError == nil)
            #expect(login.requests == [true, false, false])
        }
    }
}
