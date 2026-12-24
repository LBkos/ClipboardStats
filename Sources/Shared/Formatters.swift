import Foundation

private let shortDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "MMM d"
    return formatter
}()

func relativeTime(_ date: Date) -> String {
    let seconds = max(0, -date.timeIntervalSinceNow)
    if seconds < 60 { return "now" }
    if seconds < 3_600 { return "\(max(1, Int(seconds / 60)))m" }
    if seconds < 86_400 { return "\(max(1, Int(seconds / 3_600)))h" }
    if seconds < 604_800 { return "\(max(1, Int(seconds / 86_400)))d" }
    return shortDateFormatter.string(from: date)
}

func formatBytes(_ bytes: UInt64, style: ByteCountFormatter.CountStyle = .memory) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = style
    formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
    formatter.isAdaptive = true
    formatter.zeroPadsFractionDigits = false
    return formatter.string(fromByteCount: Int64(bytes))
}

func formatBytes(_ bytes: Int64, style: ByteCountFormatter.CountStyle = .memory) -> String {
    formatBytes(UInt64(max(0, bytes)), style: style)
}

func formatRate(_ bytesPerSecond: Double) -> String {
    if bytesPerSecond < 1_024 {
        return String(format: "%.0f B/s", bytesPerSecond)
    }
    let kilobytes = bytesPerSecond / 1_024
    if kilobytes < 1_024 {
        return String(format: "%.0f KB/s", kilobytes)
    }
    let megabytes = kilobytes / 1_024
    if megabytes < 1_024 {
        return String(format: "%.1f MB/s", megabytes)
    }
    return String(format: "%.2f GB/s", megabytes / 1_024)
}

func formatUptime(_ interval: TimeInterval) -> String {
    let total = Int(interval)
    let days = total / 86_400
    let hours = (total % 86_400) / 3_600
    let minutes = (total % 3_600) / 60
    if days > 0 { return "\(days)d \(hours)h" }
    if hours > 0 { return "\(hours)h \(minutes)m" }
    return "\(minutes)m"
}
