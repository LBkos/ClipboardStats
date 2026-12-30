import SwiftUI

struct RootView: View {
    @Environment(AppViewModel.self) private var model
    @Environment(ClipboardViewModel.self) private var store
    let quit: () -> Void
    let openActivityMonitor: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
            Divider().opacity(0.55)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().opacity(0.55)
            footer
        }
        .frame(width: 400, height: 600)
        .disabled(model.showingSettings || model.showingCleanup)
        .overlay {
            if model.showingSettings {
                SettingsView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if model.showingCleanup {
                CleanupView(viewModel: model.cleanup, onClose: model.closeOverlay)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .animation(.snappy(duration: 0.28), value: model.showingCleanup)
        .animation(.snappy(duration: 0.22), value: model.showingSettings)
        .background {
            ZStack {
                Rectangle()
                    .fill(Color.clear)
                    .glassEffect(.regular, in: Rectangle())
                Color(nsColor: .windowBackgroundColor)
                    .opacity(0.44)
                LinearGradient(
                    colors: [
                        Theme.accent.opacity(0.12),
                        Color.clear,
                        Theme.memory.opacity(0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .preferredColorScheme(CommandLine.arguments.contains("--light") ? .light : nil)
        .onExitCommand(perform: model.handleEscape)
    }

    @ViewBuilder
    private var content: some View {
        switch model.selectedTab {
        case .clipboard:
            ClipboardPane()
        case .system:
            SystemPane(viewModel: model.system, reviewStorage: model.reviewStorage)
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.33, green: 0.47, blue: 0.98),
                                Color(red: 0.57, green: 0.36, blue: 0.92)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text("Pasteboard")
                    .font(.system(size: 13, weight: .semibold))
                Text("Clipboard & system monitor")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            RecordingStatus(preferences: store.preferences)
            if model.updates.availableVersion != nil {
                Button {
                    model.updates.check()
                } label: {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(Theme.accent)
                        .font(.system(size: 17))
                }
                .buttonStyle(.plain)
                .disabled(!model.updates.canCheck)
                .accessibilityLabel(model.updates.actionTitle)
                .help(model.updates.actionTitle)
            }
            Button { model.showingSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 27, height: 27)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(",", modifiers: .command)
            .help("Settings")

            Button(action: quit) {
                Image(systemName: "power")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 27, height: 27)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Quit Pasteboard")
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 9)
    }

    private var tabBar: some View {
        GlassEffectContainer(spacing: 2) {
            HStack(spacing: 3) {
                tabButton(.clipboard, title: "Clipboard", icon: "doc.on.clipboard")
                tabButton(.system, title: "System", icon: "gauge")
            }
            .padding(3)
            .glassEffect(.regular, in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func tabButton(_ tab: AppViewModel.Tab, title: String, icon: String) -> some View {
        let selected = model.selectedTab == tab
        return Button {
            withAnimation(.snappy(duration: 0.24)) {
                model.selectedTab = tab
            }
        } label: {
            if selected {
                tabLabel(title: title, icon: icon, selected: true)
                    .glassEffect(
                        .regular.tint(Theme.accent.opacity(0.38)).interactive(),
                        in: Capsule()
                    )
            } else {
                tabLabel(title: title, icon: icon, selected: false)
            }
        }
        .buttonStyle(.plain)
    }

    private func tabLabel(title: String, icon: String, selected: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .medium))
            Text(title)
                .font(.system(size: 11, weight: .medium))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .contentShape(Capsule())
        .foregroundStyle(selected ? Color.primary : Color.secondary)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if model.selectedTab == .clipboard {
                Text("\(store.items.count) \(store.items.count == 1 ? "item" : "items")")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                if store.pinnedCount > 0 {
                    Text("· \(store.pinnedCount) pinned")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button {
                    store.clearUnpinned()
                } label: {
                    Label("Clear", systemImage: "trash")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(store.canClear ? Color.primary : Color.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .contentShape(Capsule())
                        .glassEffect(.regular.interactive(), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!store.canClear)
                .opacity(store.canClear ? 1 : 0.45)
                .help("Delete all unpinned items")
            } else {
                Text("CPU & memory · 1.5 s")
                    .help("Disk updates every 15 seconds and battery every 30 seconds.")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button {
                    openActivityMonitor()
                } label: {
                    Text("Activity Monitor")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .contentShape(Capsule())
                        .glassEffect(.regular.interactive(), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
}
