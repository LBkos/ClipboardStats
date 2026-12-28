import AppKit

if CommandLine.arguments.contains("--demo"),
   CommandLine.arguments.contains("--reset") || CommandLine.arguments.contains("--copy-first") {
    print("Clipboard commands are unavailable in demo mode.")
    exit(2)
}

if CommandLine.arguments.contains("--cleanup-selftest") {
    exit(runCleanupSelfTest() ? 0 : 1)
}

// Debug helper: wipe the local clipboard history.
if CommandLine.arguments.contains("--reset") {
    let store = ClipboardViewModel(watch: false)
    do {
        try store.clearAll()
    } catch {
        print("Could not clear all clipboard history files.")
        exit(1)
    }
    UserDefaults.standard.removeObject(forKey: "hasLaunchedBefore")
    print("Cleared clipboard history")
    exit(0)
}

// Debug helper: print two live system samples.
if CommandLine.arguments.contains("--stats") {
    let monitor = SystemMonitor()
    _ = monitor.sample()
    Thread.sleep(forTimeInterval: 1.1)
    let sample = monitor.sample()
    print(String(format: "CPU       %.1f%%  (user %.1f%%, system %.1f%%)  %d cores",
                 sample.cpuUsage * 100, sample.cpuUser * 100,
                 sample.cpuSystem * 100, sample.coreCount))
    print("CPU temp  " + (sample.cpuTemperatureCelsius.map { "\($0)°C" } ?? "unavailable"))
    print("Memory    \(formatBytes(sample.memoryUsed)) / \(formatBytes(sample.memoryTotal))  "
          + "(active \(formatBytes(sample.memoryActive)), wired \(formatBytes(sample.memoryWired)), "
          + "compressed \(formatBytes(sample.memoryCompressed)), cached \(formatBytes(sample.memoryCached)), "
          + "swap \(formatBytes(sample.swapUsed)))")
    print("Disk      \(formatBytes(sample.diskUsed, style: .file)) used / "
          + "\(formatBytes(sample.diskTotal, style: .file))")
    print("Network   down \(formatRate(sample.netDown))  up \(formatRate(sample.netUp))")
    print(String(format: "Load      %.2f   uptime %@", sample.loadAverage,
                 formatUptime(sample.uptime)))
    if let battery = sample.battery {
        print("Battery   \(battery.percent)%  charging: \(battery.isCharging)  "
              + "AC: \(battery.isOnAC)  minutes: \(battery.minutesRemaining.map(String.init) ?? "—")")
    } else {
        print("Battery   none")
    }
    exit(0)
}

// Debug helper: copy the newest stored item back to the pasteboard.
if CommandLine.arguments.contains("--copy-first") {
    let store = ClipboardViewModel(watch: false)
    if let item = store.items.first {
        print(store.copy(item) ? "Copied \(item.kind.rawValue)" : "Copy failed")
    } else {
        print("History is empty")
    }
    exit(0)
}

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = AppDelegate()
application.delegate = delegate
application.run()
