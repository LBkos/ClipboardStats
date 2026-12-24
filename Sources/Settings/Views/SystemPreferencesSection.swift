import ServiceManagement
import SwiftUI

struct SystemPreferencesSection: View {
    let preferences: SystemPreferences

    var body: some View {
        Section("System") {
            Picker("Clipboard shortcut", selection: Binding(
                get: { preferences.shortcut },
                set: { preferences.selectShortcut($0) }
            )) {
                ForEach(ClipboardShortcut.allCases, id: \.self) { shortcut in
                    Text(shortcut.title).tag(shortcut)
                }
            }
            if let error = preferences.shortcutError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }

            Toggle("Launch at login", isOn: Binding(
                get: { preferences.loginRequested },
                set: { preferences.setLoginEnabled($0) }
            ))
            if !Bundle.main.bundlePath.hasPrefix("/Applications/") || preferences.loginStatus == .notFound {
                Text("For reliable launch at login, move Pasteboard to /Applications and open it there.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if preferences.loginStatus == .requiresApproval {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Approve Pasteboard in System Settings to finish setup.").font(.caption)
                    Button("Open Login Items", action: preferences.openLoginSettings)
                }
            }
            if let error = preferences.loginError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .onAppear { preferences.refreshLoginStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            preferences.refreshLoginStatus()
        }
    }
}
