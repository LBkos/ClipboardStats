import SwiftUI

struct ClipboardPreview: View {
    @Environment(ClipboardViewModel.self) private var store
    let item: ClipItem
    let close: () -> Void
    let copy: () -> Void
    @State private var image: NSImage?
    @State private var loading = true

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: close) {
                    Label("Back", systemImage: "chevron.left")
                }
                .help("Back to history (Esc or Space)")
                Spacer()
                Text(item.appName ?? "Preview")
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Copy", action: copy)
                    .help("Copy (Return)")
            }
            .controlSize(.small)
            .buttonStyle(.glass)
            Group {
                if item.kind == .text {
                    ScrollView {
                        Text(verbatim: item.text ?? "")
                            .font(.body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                } else if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                } else if loading {
                    ProgressView()
                } else {
                    ContentUnavailableView("Image unavailable", systemImage: "photo")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(12)
        .task(id: item.id) {
            guard item.kind == .image else { return }
            let result = await store.fullImage(for: item)
            if !Task.isCancelled {
                image = result
                loading = false
            }
        }
    }
}
