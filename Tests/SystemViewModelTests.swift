import Foundation
import Testing
@testable import ClipboardStats

@MainActor
struct SystemViewModelTests {
    @Test func dashboardRetainsOnlyTheLatestSixtySamples() {
        let system = SystemViewModel(demo: true) {
            Issue.record("Demo must never start sampling")
            return SystemMonitor()
        }
        for tick in 1...65 {
            system.record(SystemSnapshot(cpuUsage: Double(tick) / 100))
        }
        #expect(system.cpuHistory == (6...65).map { Double($0) / 100 })
        #expect(system.cpuPercent == 65 && system.snapshot.cpuUsage == 0.65)
    }

    @Test func presentationHandlesBatteryAndDiskBoundaries() {
        let system = SystemViewModel(demo: true)
        var sample = SystemSnapshot(memoryUsed: 200, memoryTotal: 100, diskUsed: 75, diskTotal: 50)
        system.record(sample)
        #expect(system.memoryPercent == 100)
        #expect(system.freeDisk == 0)
        #expect(system.batteryStatus == "No battery detected")
        sample.battery = BatteryInfo(percent: 78, isCharging: false, isOnAC: false, minutesRemaining: 83)
        sample.diskTotal = 100
        system.record(sample)
        #expect(system.freeDisk == 25)
        #expect(system.batterySymbol == "battery.75")
        #expect(system.batteryStatus == "1h 23m remaining")
        sample.battery?.isCharging = true
        system.record(sample)
        #expect(system.batteryStatus == "Charging")
    }
}
