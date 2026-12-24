import Foundation
import Testing
@testable import ClipboardStats

struct SystemMonitorTests {
    @Test func slowCountersKeepTheirValuesBetweenRefreshes() {
        var currentReads = 0
        var diskReads = 0
        var batteryReads = 0
        let monitor = SystemMonitor(readCurrent: {
            currentReads += 1
            return SystemSnapshot(memoryUsed: UInt64(currentReads))
        }, readDisk: {
            diskReads += 1
            return (UInt64(diskReads), 100)
        }, readBattery: {
            batteryReads += 1
            // A Mac without a battery should also use the full refresh interval.
            guard batteryReads > 1 else { return nil }
            return BatteryInfo(percent: 75, isCharging: false, isOnAC: false)
        })

        let start = ContinuousClock.now
        #expect(SystemMonitor.interval == .milliseconds(1_500))
        for index in 0...21 {
            let sample = monitor.sample(at: start + SystemMonitor.interval * index)
            #expect(sample.memoryUsed == UInt64(index + 1))
            #expect(sample.diskUsed == UInt64(index / 10 + 1))
            #expect(sample.diskTotal == 100)
            #expect(sample.battery?.percent == (index < 20 ? nil : 75))
        }
        #expect(currentReads == 22)
        #expect(diskReads == 3)
        #expect(batteryReads == 2)

        let wake = start + .seconds(3_600)
        _ = monitor.sample(at: wake)
        _ = monitor.sample(at: wake + SystemMonitor.interval)
        #expect(diskReads == 4)
        #expect(batteryReads == 3)
    }

    @Test @MainActor func samplesOffMainThreadAndDeliversOnMainActor() async {
        var received: SystemSnapshot?
        let task = SystemMonitor.start(makeMonitor: {
            SystemMonitor(readCurrent: {
                #expect(!Thread.isMainThread)
                return SystemSnapshot(memoryUsed: 123)
            }, readDisk: { (5, 10) }, readBattery: { nil })
        }, receive: { snapshot in
            MainActor.preconditionIsolated()
            received = snapshot
            withUnsafeCurrentTask { $0?.cancel() }
        })
        await task.value
        #expect(received?.memoryUsed == 123)
        #expect(received?.diskUsed == 5)
        #expect(task.isCancelled)
    }

    @Test @MainActor func cancelledSampleIsNeverPublished() async {
        let task = SystemMonitor.start(makeMonitor: {
            SystemMonitor(readCurrent: {
                withUnsafeCurrentTask { $0?.cancel() }
                return SystemSnapshot()
            }, readDisk: { (0, 0) }, readBattery: { nil })
        }, receive: { _ in
            Issue.record("A cancelled monitor delivered a stale snapshot")
        })
        await task.value
        #expect(task.isCancelled)
    }
}
