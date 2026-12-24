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
}
