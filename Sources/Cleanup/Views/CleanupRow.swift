import SwiftUI

struct CleanupRow: View {
    let category: CleanupCategory
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: category.selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(category.selected ? Theme.accent : Color.secondary.opacity(0.55))

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.target.title)
                        .font(.system(size: 11.5, weight: .medium))
                    Text(category.target.detail)
                        .font(.system(size: 8.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 6)

                Text(category.size > 0 ? formatBytes(category.size, style: .file) : "—")
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(category.selected
                          ? Theme.accent.opacity(0.09)
                          : Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(category.selected
                                  ? Theme.accent.opacity(0.22)
                                  : Color.primary.opacity(0.05),
                                  lineWidth: 0.6)
            )
        }
        .buttonStyle(.plain)
        .help(category.target.urls.map(\.path).joined(separator: "\n"))
    }
}
