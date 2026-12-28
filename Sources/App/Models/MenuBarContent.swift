import Foundation

/// AppKit measures a fixed sample so changing values never move nearby items.
struct MenuBarContent: Equatable, Sendable {
    let title: String
    let widthSample: String
    let toolTip: String
    let paused: Bool

    init(metrics: Set<MenuMetric>, snapshot: SystemSnapshot, paused: Bool) {
        self.paused = paused
        let ordered = MenuMetric.allCases.filter(metrics.contains)
        title = ordered.map { $0.display(snapshot) }.joined(separator: " · ")
        widthSample = ordered.map(\.widthSample).joined(separator: " · ")
        let status = paused ? "Pasteboard (paused)" : "Pasteboard"
        let cpu = Int((snapshot.cpuUsage * 100).rounded())
        let temperature = snapshot.cpuTemperatureCelsius.map { " · \($0)°C" } ?? ""
        let memory = Int((snapshot.memoryFraction * 100).rounded())
        toolTip = "\(status) — CPU \(cpu)%\(temperature) · Memory \(memory)% · ↓ \(formatRate(snapshot.netDown)) ↑ \(formatRate(snapshot.netUp))"
    }
}
