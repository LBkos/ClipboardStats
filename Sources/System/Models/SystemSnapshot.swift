import Foundation

struct BatteryInfo: Equatable, Sendable {
    var percent: Int
    var isCharging: Bool
    var isOnAC: Bool
    var minutesRemaining: Int?
}

struct SystemSnapshot: Equatable, Sendable {
    var cpuUsage: Double = 0
    var cpuUser: Double = 0
    var cpuSystem: Double = 0
    var cpuTemperatureCelsius: Int?
    var coreCount: Int = ProcessInfo.processInfo.processorCount
    var memoryUsed: UInt64 = 0
    var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var memoryActive: UInt64 = 0
    var memoryWired: UInt64 = 0
    var memoryCompressed: UInt64 = 0
    var memoryCached: UInt64 = 0
    var swapUsed: UInt64 = 0
    var diskUsed: UInt64 = 0
    var diskTotal: UInt64 = 0
    var netDown: Double = 0
    var netUp: Double = 0
    var uptime: TimeInterval = 0
    var loadAverage: Double = 0
    var battery: BatteryInfo? = nil
    var sampledAt: Date = Date()

    var memoryFraction: Double {
        memoryTotal > 0 ? min(1, Double(memoryUsed) / Double(memoryTotal)) : 0
    }

    var diskFraction: Double {
        diskTotal > 0 ? min(1, Double(diskUsed) / Double(diskTotal)) : 0
    }
}
