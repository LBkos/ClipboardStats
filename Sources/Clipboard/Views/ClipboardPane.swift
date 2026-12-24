import AppKit
import SwiftUI

struct ClipboardPane: View {
    @Environment(ClipboardViewModel.self) private var store
    @Environment(AppViewModel.self) private var model
    @State private var navigation = ClipboardNavigation()
    private enum Focus { case search, history }
    @FocusState private var focus: Focus?

    var body: some View {
        VStack(spacing: 0) {
            if navigation.preview == nil { searchBar }
            if let warning = store.warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
            if let item = navigation.preview {
                ClipboardPreview(item: item, close: closePreview, copy: { copy(item) })
                    .id(item.id)
            } else if let sections = store.search.sections {
                if sections.isEmpty {
                    emptyState
                } else {
                    list(sections)
                }
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ClipboardKeyHandler(handle: handleKey))
        .onChange(of: model.clipboardSession, initial: true) { resetNavigation() }
        .onChange(of: model.showingSettings) { resetNavigation() }
        .onChange(of: store.query) { resetNavigation() }
        .onChange(of: store.itemsRevision) {
            if navigation.selectedID != nil { resetNavigation() }
        }
        .onChange(of: focus) {
            if focus == .search { navigation.reset() }
        }
    }

    private func resetNavigation() {
        navigation.reset()
        focus = model.showingSettings ? nil : .search
    }

    private func closePreview() {
        navigation.closePreview()
        focus = .history
    }

    private func handleKey(_ key: ClipboardNavigation.Key, repeating: Bool) -> Bool {
        guard model.selectedTab == .clipboard, !model.showingSettings, !model.showingCleanup else {
            return false
        }
        switch navigation.handle(key, sections: store.search.sections, editing: focus == .search,
                                 repeating: repeating) {
        case .passThrough:
            return false
        case .copy(let item):
            copy(item)
        case .handled:
            focus = navigation.preview == nil ? .history : nil
        }
        return true
    }

    private func copy(_ item: ClipItem) {
        Task {
            if await store.copyForPaste(item) {
                model.dismiss()
            }
        }
    }

    private var searchBar: some View {
        @Bindable var store = store
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search clipboard", text: $store.query)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .focused($focus, equals: .search)
            if !store.query.isEmpty {
                Button {
                    store.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassEffect(
            store.query.isEmpty
                ? .regular
                : .regular.tint(Theme.accent.opacity(0.22)),
            in: Capsule()
        )
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 7)
    }

    private func list(_ sections: ClipboardSections) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !sections.pinned.isEmpty {
                        sectionLabel("Pinned")
                        ForEach(sections.pinned) { item in row(item) }
                        if !sections.recent.isEmpty {
                            sectionLabel("Recent")
                        }
                    }
                    ForEach(sections.recent) { item in row(item) }
                }
                .padding(.horizontal, 7)
                .padding(.bottom, 8)
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: .history)
            .onKeyPress(characters: .alphanumerics) { press in
                guard press.modifiers.isDisjoint(with: [.command, .control, .option]),
                      !model.showingSettings else { return .ignored }
                store.query += press.characters
                focus = .search
                return .handled
            }
            .onChange(of: navigation.selectedID, initial: true) {
                if let id = navigation.selectedID {
                    reader.scrollTo(id)
                }
            }
        }
    }

    private func row(_ item: ClipItem) -> some View {
        ClipRow(item: item, selected: navigation.selectedID == item.id, copy: { copy(item) }) {
            focus = nil
            navigation.showPreview(item)
        }
        .id(item.id)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 8.5, weight: .semibold))
            .kerning(0.5)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.top, 7)
            .padding(.bottom, 2)
    }

    private var emptyState: some View {
        VStack(spacing: 7) {
            Image(systemName: store.items.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
            Text(store.items.isEmpty ? "Nothing copied yet" : "No matches")
                .font(.system(size: 12, weight: .medium))
            Text(store.items.isEmpty
                 ? "Anything you copy shows up here.\nClick an item to put it back on the clipboard."
                 : "Try a different search term.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
