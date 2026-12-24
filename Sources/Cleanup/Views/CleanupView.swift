import AppKit
import SwiftUI

struct CleanupView: View {
    let viewModel: CleanupViewModel
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            content
            Divider().opacity(0.5)
            footer
        }
        .frame(width: 400, height: 600)
        .background {
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                LinearGradient(
                    colors: [
                        Theme.accent.opacity(0.12),
                        Color.clear,
                        Theme.memory.opacity(0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .onAppear { viewModel.open() }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 27, height: 27)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isCleaning)
            .opacity(viewModel.isCleaning ? 0.4 : 1)
            .help("Back")

            VStack(alignment: .leading, spacing: 1) {
                Text("Clear System Data")
                    .font(.system(size: 13, weight: .semibold))
                Text(viewModel.isDemo ? "Demo preview" : "Estimated size of reviewed files")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button {
                viewModel.rescan()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 27, height: 27)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canScan)
            .opacity(viewModel.canScan ? 1 : 0.4)
            .help("Scan again")
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 9)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(viewModel.isScanning ? "SCANNING…" : "CATEGORIES")
                        .font(.system(size: 8.5, weight: .semibold))
                        .kerning(0.5)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button(viewModel.allSelected ? "None" : "All") {
                        viewModel.setAll(!viewModel.allSelected)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .disabled(!viewModel.canSelect)
                }
                .padding(.horizontal, 2)

                if viewModel.categories.isEmpty && (viewModel.isScanning || viewModel.isCleaning) {
                    ProgressView().controlSize(.small).padding(.vertical, 30)
                        .frame(maxWidth: .infinity)
                } else if viewModel.categories.isEmpty {
                    Text("Nothing cleanable was found on this Mac.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 30)
                } else {
                    ForEach(viewModel.categories) { category in
                        CleanupRow(category: category) {
                            viewModel.toggle(category.id)
                        }
                        .disabled(!viewModel.canSelect)
                    }
                }

                safetyNote
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
    }

    private var safetyNote: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "lock.shield")
                .font(.system(size: 10))
            Text("Only caches, logs, temp files and build artifacts are removed. "
                 + "Documents, photos, app data and settings are never touched.")
                .font(.system(size: 8.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.secondary)
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .padding(.top, 2)
    }

    @ViewBuilder
    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if viewModel.isDemo {
                Label("Demo only. Scanning and deletion are disabled.", systemImage: "info.circle")
                    .font(.caption)
            } else if viewModel.isCleaning {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.small)
                    Text("Cleaning selected files…")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
            } else if let freed = viewModel.lastFreed {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.network)
                    Text(freed > 0
                         ? "Removed about \(formatBytes(freed, style: .file))"
                         : "No space reclaimed")
                        .font(.system(size: 11, weight: .semibold))
                    Spacer(minLength: 4)
                    Button("Done", action: onClose)
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
                if viewModel.lastFailures > 0 {
                    Text("Skipped \(viewModel.lastFailures) files that changed, were busy or were unavailable.")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.secondary)
                }
            } else if viewModel.isConfirming {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Delete \(formatBytes(viewModel.selectedTotal, style: .file))?")
                            .font(.system(size: 11, weight: .semibold))
                        Text("This cannot be undone.")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Button("Keep") {
                        viewModel.cancelConfirmation()
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    Button("Delete") {
                        viewModel.confirmDeletion()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .controlSize(.small)
                }
            } else {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(viewModel.isScanning ? "Scanning…" : "Selected")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                        Text(viewModel.isScanning
                             ? "—"
                             : (viewModel.selectedTotal > 0
                                ? formatBytes(viewModel.selectedTotal, style: .file)
                                : "Nothing"))
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                    }
                    Spacer(minLength: 4)
                    Button("Cancel", action: onClose)
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    Button("Clean") {
                        viewModel.requestCleanup()
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.small)
                    .disabled(!viewModel.canRequestCleanup)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}
