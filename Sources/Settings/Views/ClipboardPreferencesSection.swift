import SwiftUI

struct ClipboardPreferencesSection: View {
    @Bindable var preferences: ClipboardPreferences
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        Section("Clipboard privacy") {
            if let deadline = preferences.pausedUntil {
                HStack {
                    Label("Paused until \(deadline, style: .time)", systemImage: "pause.circle")
                    Spacer()
                    Button("Resume") { preferences.resume() }
                }
            } else {
                LabeledContent("Recording") {
                    Menu("Pause for…") {
                        Button("5 minutes") { preferences.pause(for: 300) }
                        Button("15 minutes") { preferences.pause(for: 900) }
                        Button("1 hour") { preferences.pause(for: 3600) }
                        Button("8 hours") { preferences.pause(for: 28800) }
                    }
                    .fixedSize()
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Picker("Auto-delete after", selection: $preferences.retention) {
                    ForEach(ClipboardPreferences.Retention.allCases, id: \.self) { duration in
                        Text(duration.title).tag(duration)
                    }
                }
                .pickerStyle(.menu)
                Text("This also applies to existing history. Pinned items are kept.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Excluded apps")
                    Spacer()
                    Button("Choose App…") {
                        Task { await viewModel.chooseApp(for: preferences) }
                    }
                    .disabled(viewModel.isChoosingApp)
                }
                Text("Skip new copies from these apps. With exclusions enabled, unknown sources are also skipped.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(preferences.excludedBundleIDs, id: \.self) { id in
                    HStack {
                        Text(id).lineLimit(1).truncationMode(.middle).help(id)
                        Spacer()
                        Button {
                            preferences.include(id)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(id) from exclusions")
                        .help("Allow copies from this app")
                    }
                }
                HStack {
                    TextField("Bundle ID", text: $viewModel.bundleID, prompt: Text("Bundle ID, e.g. com.apple.Safari"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { viewModel.addExclusion(to: preferences) }
                    Button("Add") { viewModel.addExclusion(to: preferences) }
                        .disabled(!viewModel.canAddExclusion)
                }
                if let message = viewModel.message {
                    Text(message).font(.caption).foregroundStyle(.orange)
                }
            }
        }
    }
}
