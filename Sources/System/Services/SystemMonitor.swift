import Foundation

/// One instance per sampling loop. Only the resulting snapshots cross to the UI.
final class SystemMonitor {
    static let interval = Duration.milliseconds(1_500)
    typealias Instant = ContinuousClock.Instant
    typealias Disk = (used: UInt64, total: UInt64)

    private let readCurrent: () -> SystemSnapshot
    private let readDisk: () -> Disk
    private let readBattery: () -> BatteryInfo?
    private var disk: Disk = (0, 0)
    private var battery: BatteryInfo?
    private var nextDisk: Instant?
    private var nextBattery: Instant?

    convenience init() {
        let counters = SystemCounters()
        self.init(readCurrent: counters.sampleCurrent,
                  readDisk: counters.sampleDisk,
                  readBattery: counters.sampleBattery)
    }

    init(readCurrent: @escaping () -> SystemSnapshot,
         readDisk: @escaping () -> Disk,
         readBattery: @escaping () -> BatteryInfo?) {
        self.readCurrent = readCurrent
        self.readDisk = readDisk
        self.readBattery = readBattery
    }

    func sample(at tick: Instant = .now) -> SystemSnapshot {
        var snapshot = readCurrent()
        if tick >= (nextDisk ?? tick) {
            disk = readDisk()
            nextDisk = tick + .seconds(15)
        }
        if tick >= (nextBattery ?? tick) {
            battery = readBattery()
            nextBattery = tick + .seconds(30)
        }
        snapshot.diskUsed = disk.used
        snapshot.diskTotal = disk.total
        snapshot.battery = battery
        return snapshot
    }

    static func start(makeMonitor: @escaping @Sendable () -> SystemMonitor = { SystemMonitor() },
                      receive: @escaping @MainActor @Sendable (SystemSnapshot) -> Void) -> Task<Void, Never> {
        Task.detached(priority: .utility) {
            let monitor = makeMonitor()
            var tick = Instant.now
            while !Task.isCancelled {
                // Skip missed ticks after sleep instead of queuing catch-up samples.
                if tick + interval <= .now { tick = .now }
                let snapshot = monitor.sample(at: tick)
                await MainActor.run {
                    if !Task.isCancelled { receive(snapshot) }
                }
                tick += interval
                if tick <= .now { tick = .now + interval }
                do {
                    try await Task.sleep(until: tick, tolerance: .milliseconds(75), clock: .continuous)
                } catch {
                    return
                }
            }
        }
    }
}
