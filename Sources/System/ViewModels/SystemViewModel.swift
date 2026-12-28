import Foundation
import Observation

@MainActor
@Observable
final class SystemViewModel {
    private(set) var snapshot = SystemSnapshot()
    private(set) var cpuHistory: [Double] = []
    @ObservationIgnored private var monitoring: Task<Void, Never>?

    init(demo: Bool, makeMonitor: @escaping @Sendable () -> SystemMonitor = { SystemMonitor() }) {
        if demo {
            loadDemoDashboard()
        } else {
            monitoring = SystemMonitor.start(makeMonitor: makeMonitor) { [weak self] in
                self?.record($0)
            }
        }
    }

    deinit { monitoring?.cancel() }

    func stop() {
        monitoring?.cancel()
        monitoring = nil
    }

    func record(_ sample: SystemSnapshot) {
        snapshot = sample
        cpuHistory.append(sample.cpuUsage)
        if cpuHistory.count > 60 {
            cpuHistory.removeFirst(cpuHistory.count - 60)
        }
    }

    var cpuPercent: Int { Int((snapshot.cpuUsage * 100).rounded()) }
    var memoryPercent: Int { Int((snapshot.memoryFraction * 100).rounded()) }
    var freeDisk: UInt64 { snapshot.diskTotal - min(snapshot.diskTotal, snapshot.diskUsed) }

    var batterySymbol: String {
        guard let battery = snapshot.battery else { return "bolt.fill" }
        let rounded = min(100, max(0, (battery.percent / 25) * 25))
        return "battery.\(rounded)"
    }

    var batteryStatus: String {
        guard let battery = snapshot.battery else { return "No battery detected" }
        if battery.isCharging { return "Charging" }
        if battery.isOnAC { return "On AC power" }
        if let minutes = battery.minutesRemaining {
            return "\(minutes / 60)h \(minutes % 60)m remaining"
        }
        return "On battery"
    }

    // MARK: - Snapshot data

    private func loadDemoDashboard() {
        var sample = SystemSnapshot()
        sample.cpuUsage = 0.18
        sample.cpuUser = 0.12
        sample.cpuSystem = 0.06
        sample.cpuTemperatureCelsius = 48
        sample.coreCount = 10
        sample.memoryTotal = 32 * 1024 * 1024 * 1024
        sample.memoryUsed = 20_140_000_000
        sample.memoryActive = 12_400_000_000
        sample.memoryWired = 4_100_000_000
        sample.memoryCompressed = 2_600_000_000
        sample.memoryCached = 7_300_000_000
        sample.swapUsed = 512 * 1024 * 1024
        sample.diskTotal = 994 * 1_000_000_000
        sample.diskUsed = 612 * 1_000_000_000
        sample.netDown = 1_240_000
        sample.netUp = 86_000
        sample.uptime = 3 * 86_400 + 7 * 3_600 + 12 * 60
        sample.loadAverage = 2.41
        sample.battery = BatteryInfo(percent: 82,
                                     isCharging: false,
                                     isOnAC: false,
                                     minutesRemaining: 245)
        sample.sampledAt = Date()
        snapshot = sample

        cpuHistory = (0..<60).map { index in
            let value = 0.16
                + 0.09 * sin(Double(index) * 0.33)
                + 0.04 * sin(Double(index) * 0.91)
            return min(max(value, 0.02), 0.95)
        }
    }
}
