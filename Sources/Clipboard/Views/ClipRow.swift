import AppKit
import SwiftUI

struct ClipRow: View {
    let item: ClipItem
    let selected: Bool
    let copy: () -> Void
    let preview: () -> Void

    @Environment(ClipboardViewModel.self) private var store
    @State private var hovering = false
    @State private var thumbnail: NSImage?

    var body: some View {
        HStack(spacing: 6) {
            HStack(alignment: .center, spacing: 9) {
                leadingIcon
                VStack(alignment: .leading, spacing: 3) {
                    content
                    meta
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: copy)

            actions
                .opacity(hovering ? 1 : 0)
                .allowsHitTesting(hovering)
                .frame(width: 41, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.2) : Color.primary.opacity(hovering ? 0.07 : 0))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(selected ? Theme.accent : Color.primary.opacity(hovering ? 0.08 : 0),
                                      lineWidth: selected ? 1 : 0.5)
                )
        )
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.1)) {
                hovering = inside
            }
        }
        .contextMenu {
            Button("Copy", action: copy)
            if item.kind != .files {
                Button("Preview", action: preview)
            }
            Button(item.pinned ? "Unpin" : "Pin") { store.togglePin(item) }
            Divider()
            Button("Delete", role: .destructive) { store.delete(item) }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(item.kind == .files ? "Click to copy" : "Click to copy. Use ↑ or ↓ and Space to preview.")
        .task(id: item.id) {
            guard item.kind == .image else { return }
            let image = await store.thumbnailImage(for: item)
            if !Task.isCancelled { thumbnail = image }
        }
    }

    private var leadingIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
                )
            if let icon = store.icon(for: item) {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 26, height: 26)
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .text:
            Text(verbatim: String((item.text ?? "").prefix(512)))
                .font(.system(size: 11.5))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.primary)
        case .image:
            if let image = thumbnail {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 152, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                    )
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "photo")
                    Text("Image")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        case .files:
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array((item.files ?? []).prefix(2).enumerated()), id: \.offset) { _, path in
                    HStack(spacing: 4) {
                        Image(systemName: "doc.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                        Text((path as NSString).lastPathComponent)
                            .font(.system(size: 11))
                            .lineLimit(1)
                    }
                }
                if let files = item.files, files.count > 2 {
                    Text("+\(files.count - 2) more")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 13)
                }
            }
        }
    }

    private var meta: some View {
        HStack(spacing: 4) {
            Text(relativeTime(item.date))
            if let name = item.appName, !name.isEmpty {
                Text("·")
                Text(name).lineLimit(1)
            }
            if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 7.5))
                    .foregroundStyle(Theme.accent)
            }
        }
        .font(.system(size: 9.5))
        .foregroundStyle(.secondary)
    }

    private var actions: some View {
        HStack(spacing: 2) {
            RowIconButton(symbol: item.pinned ? "pin.slash.fill" : "pin",
                          help: item.pinned ? "Unpin" : "Pin") {
                store.togglePin(item)
            }
            RowIconButton(symbol: "xmark", help: "Delete") {
                store.delete(item)
            }
        }
    }

    private var fallbackSymbol: String {
        switch item.kind {
        case .text: return "text.alignleft"
        case .image: return "photo"
        case .files: return "doc"
        }
    }

}
