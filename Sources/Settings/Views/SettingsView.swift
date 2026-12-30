import SwiftUI

struct SettingsView: View {
    @Environment(AppViewModel.self) private var model
    @State private var viewModel = SettingsViewModel()

    private var menuBar: MenuBarPreferences { model.menuBar }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Settings", systemImage: "gearshape")
                    .font(.headline)
                Spacer()
                Button("Done") { model.showingSettings = false }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
            .padding(12)
            Divider()
            Form {
                if model.isDemo {
                    Text("Demo settings last only for this session.")
                        .foregroundStyle(.secondary)
                } else {
                    updatesSection
                    SystemPreferencesSection(preferences: model.systemPreferences)
                    ClipboardPreferencesSection(preferences: model.clipboard.preferences, viewModel: viewModel)
                }
                Section("Menu bar") {
                    ForEach(MenuMetric.allCases, id: \.self) { metric in
                        Toggle(metric.rawValue, isOn: Binding(
                            get: { menuBar.metrics.contains(metric) },
                            set: { _ in menuBar.toggle(metric) }
                        ))
                        .disabled(menuBar.metrics == [metric])
                    }
                    if menuBar.metrics.contains(.network) {
                        Text("↓ Download and ↑ upload in bytes per second. K, M and G indicate KB, MB and GB.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Clipboard shortcuts") {
                    LabeledContent("Select a result", value: "↑  ↓")
                    LabeledContent("Copy selection", value: "Return")
                    LabeledContent("Preview selection", value: "Space")
                    LabeledContent("Close preview", value: "Esc")
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 400, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var updatesSection: some View {
        let updates = model.updates
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return Section("Software Update") {
            HStack {
                Text("Pasteboard " + (version ?? ""))
                Spacer()
                Button(updates.actionTitle) { updates.check() }
                    .disabled(!updates.canCheck)
            }
            if let message = updates.startupError {
                Text(message).foregroundStyle(.secondary)
            } else if updates.started {
                Toggle("Automatically check for updates", isOn: Binding(
                    get: { updates.automaticChecks },
                    set: { updates.setAutomaticChecks($0) }
                ))
            }
            Link("GitHub Releases", destination: URL(string: "https://github.com/LBkos/ClipboardStats/releases")!)
                .font(.caption)
        }
    }
}
