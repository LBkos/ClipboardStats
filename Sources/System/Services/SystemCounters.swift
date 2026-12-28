import Foundation
import Darwin
import IOKit.ps

/// CPU and network are delta-based, so the first sample returns zeros.
final class SystemCounters {
    private struct CPUTicks {
        var user: UInt32
        var system: UInt32
        var idle: UInt32
        var nice: UInt32
    }

    private var previousTicks: [CPUTicks] = []
    private let temperatureSensor = CPUTemperatureSensor()
    private var previousNetDown: UInt64 = 0
    private var previousNetUp: UInt64 = 0
    private var previousNetTime: TimeInterval = 0
    private var hasNetSample = false

    func sampleCurrent() -> SystemSnapshot {
        var snapshot = SystemSnapshot()

        let cpu = sampleCPU()
        snapshot.cpuUsage = cpu.usage
        snapshot.cpuUser = cpu.user
        snapshot.cpuSystem = cpu.system
        snapshot.cpuTemperatureCelsius = temperatureSensor.read()
        snapshot.coreCount = cpu.cores

        let memory = sampleMemory()
        snapshot.memoryActive = memory.active
        snapshot.memoryWired = memory.wired
        snapshot.memoryCompressed = memory.compressed
        snapshot.memoryCached = memory.cached
        snapshot.memoryUsed = memory.used
        snapshot.memoryTotal = memory.total
        snapshot.swapUsed = memory.swap

        let net = sampleNetwork()
        snapshot.netDown = net.down
        snapshot.netUp = net.up

        snapshot.uptime = ProcessInfo.processInfo.systemUptime
        var loads = [Double](repeating: 0, count: 3)
        loads.withUnsafeMutableBufferPointer { buffer in
            _ = getloadavg(buffer.baseAddress, 3)
        }
        snapshot.loadAverage = loads[0]
        snapshot.sampledAt = Date()
        return snapshot
    }

    // MARK: - CPU

    private func sampleCPU() -> (usage: Double, user: Double, system: Double, cores: Int) {
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0
        var numCPUs: natural_t = 0

        let result = host_processor_info(mach_host_self(),
                                         PROCESSOR_CPU_LOAD_INFO,
                                         &numCPUs,
                                         &cpuInfo,
                                         &numCpuInfo)
        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return (0, 0, 0, Int(numCPUs))
        }
        defer {
            vm_deallocate(mach_task_self_,
                          vm_address_t(bitPattern: info),
                          vm_size_t(Int(numCpuInfo) * MemoryLayout<integer_t>.stride))
        }

        let stateMax = Int(CPU_STATE_MAX)
        var ticks: [CPUTicks] = []
        ticks.reserveCapacity(Int(numCPUs))

        var deltaUser = 0.0
        var deltaSystem = 0.0
        var deltaNice = 0.0
        var deltaIdle = 0.0

        for index in 0..<Int(numCPUs) {
            let base = index * stateMax
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let system = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            ticks.append(CPUTicks(user: user, system: system, idle: idle, nice: nice))

            guard index < previousTicks.count else { continue }
            let previous = previousTicks[index]
            deltaUser += Double(user &- previous.user)
            deltaSystem += Double(system &- previous.system)
            deltaNice += Double(nice &- previous.nice)
            deltaIdle += Double(idle &- previous.idle)
        }

        previousTicks = ticks

        let total = deltaUser + deltaSystem + deltaNice + deltaIdle
        guard total > 0 else { return (0, 0, 0, Int(numCPUs)) }

        return ((deltaUser + deltaSystem + deltaNice) / total,
                (deltaUser + deltaNice) / total,
                deltaSystem / total,
                Int(numCPUs))
    }

    // MARK: - Memory

    private func sampleMemory() -> (used: UInt64, total: UInt64, active: UInt64,
                                    wired: UInt64, compressed: UInt64,
                                    cached: UInt64, swap: UInt64) {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride
                                           / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)

        guard result == KERN_SUCCESS, page > 0 else {
            return (0, ProcessInfo.processInfo.physicalMemory, 0, 0, 0, 0, 0)
        }

        let active = UInt64(stats.active_count) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let cached = (UInt64(stats.inactive_count) + UInt64(stats.speculative_count)) * page
        let total = ProcessInfo.processInfo.physicalMemory
        let used = min(total, active + wired + compressed)

        return (used, total, active, wired, compressed, cached, readSwap())
    }

    private func readSwap() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        let result = sysctlbyname("vm.swapusage", &usage, &size, nil, 0)
        return result == 0 ? UInt64(usage.xsu_used) : 0
    }

    // MARK: - Disk

    func sampleDisk() -> (used: UInt64, total: UInt64) {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey,
                                        .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else {
            return (0, 0)
        }
        let total = UInt64(values.volumeTotalCapacity ?? 0)
        let available = UInt64(max(0, values.volumeAvailableCapacityForImportantUsage ?? 0))
        return (total > available ? total - available : 0, total)
    }

    // MARK: - Network

    private func sampleNetwork() -> (down: Double, up: Double) {
        var totalDown: UInt64 = 0
        var totalUp: UInt64 = 0

        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0, let first = addresses else { return (0, 0) }
        defer { freeifaddrs(first) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            if let address = interface.ifa_addr,
               address.pointee.sa_family == UInt8(AF_LINK),
               let dataPointer = interface.ifa_data {
                let name = String(cString: interface.ifa_name)
                let flags = Int32(bitPattern: interface.ifa_flags)
                let isUp = (flags & IFF_UP) != 0
                let isLoopback = (flags & IFF_LOOPBACK) != 0
                if isUp && !isLoopback && !shouldIgnoreInterface(name) {
                    let data = dataPointer.assumingMemoryBound(to: if_data.self).pointee
                    totalDown += UInt64(data.ifi_ibytes)
                    totalUp += UInt64(data.ifi_obytes)
                }
            }
            pointer = interface.ifa_next
        }

        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - previousNetTime
        var downRate = 0.0
        var upRate = 0.0
        if hasNetSample, elapsed > 0.1 {
            if totalDown >= previousNetDown {
                downRate = Double(totalDown - previousNetDown) / elapsed
            }
            if totalUp >= previousNetUp {
                upRate = Double(totalUp - previousNetUp) / elapsed
            }
        }

        previousNetDown = totalDown
        previousNetUp = totalUp
        previousNetTime = now
        hasNetSample = true
        return (downRate, upRate)
    }

    private func shouldIgnoreInterface(_ name: String) -> Bool {
        let ignoredPrefixes = ["lo", "utun", "awdl", "llw", "bridge", "gif", "stf", "ap", "anpi"]
        return ignoredPrefixes.contains { name.hasPrefix($0) }
    }

    // MARK: - Battery

    func sampleBattery() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }

            let current = description[kIOPSCurrentCapacityKey as String] as? Int ?? 0
            let maximum = description[kIOPSMaxCapacityKey as String] as? Int ?? 100
            let charging = description[kIOPSIsChargingKey as String] as? Bool ?? false
            let state = description[kIOPSPowerSourceStateKey as String] as? String
            let minutes = description[kIOPSTimeToEmptyKey as String] as? Int

            let percent = maximum > 0
                ? Int((Double(current) / Double(maximum) * 100).rounded())
                : current
            return BatteryInfo(percent: percent,
                               isCharging: charging,
                               isOnAC: state == (kIOPSACPowerValue as String),
                               minutesRemaining: (minutes ?? -1) > 0 ? minutes : nil)
        }
        return nil
    }
}
