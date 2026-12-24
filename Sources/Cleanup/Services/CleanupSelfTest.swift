import Foundation

/// Exercises the real catalog and engine against a fake home directory.
/// Verifies that caches are removed while Documents, Desktop, Application
/// Support, simulator devices and fresh temp files survive.
func runCleanupSelfTest() -> Bool {
    let fileManager = FileManager.default
    let base = fileManager.temporaryDirectory
        .appendingPathComponent("cleanup-selftest-" + UUID().uuidString, isDirectory: true)
    do {
        try fileManager.createDirectory(at: base, withIntermediateDirectories: false)
    } catch {
        print("Cleanup self-test: FAILED to create test directory")
        return false
    }
    defer { try? fileManager.removeItem(at: base) }

    let home = base.appendingPathComponent("home", isDirectory: true)
    let temporary = base.appendingPathComponent("tmp", isDirectory: true)

    var failures: [String] = []
    func check(_ condition: Bool, _ message: String) {
        if !condition { failures.append(message) }
    }

    func makeFile(_ url: URL, bytes: Int, age: TimeInterval = 0) {
        try? fileManager.createDirectory(at: url.deletingLastPathComponent(),
                                         withIntermediateDirectories: true)
        _ = fileManager.createFile(atPath: url.path,
                                   contents: Data(repeating: 0x41, count: bytes))
        if age > 0 {
            try? fileManager.setAttributes(
                [.modificationDate: Date().addingTimeInterval(-age)],
                ofItemAtPath: url.path
            )
        }
    }

    let library = home.appendingPathComponent("Library", isDirectory: true)
    let caches = library.appendingPathComponent("Caches", isDirectory: true)
    let developer = library.appendingPathComponent("Developer", isDirectory: true)
    let xcode = developer.appendingPathComponent("Xcode", isDirectory: true)

    let appCacheFile = caches.appendingPathComponent("com.example.app/cache.bin")
    let swiftPMFile = caches.appendingPathComponent("org.swift.swiftpm/package.bin")
    let homebrewFile = caches.appendingPathComponent("Homebrew/download.bin")
    let npmFile = home.appendingPathComponent(".npm/_cacache/npm.bin")
    let logFile = library.appendingPathComponent("Logs/app.log")
    let derivedFile = xcode.appendingPathComponent("DerivedData/Project/Build/obj.bin")
    let deviceSupportFile = xcode.appendingPathComponent("iOS DeviceSupport/17.0/symbols.bin")
    let simCacheFile = developer.appendingPathComponent("CoreSimulator/Caches/runtime.bin")
    let simDeviceFile = developer.appendingPathComponent("CoreSimulator/Devices/device/data.bin")
    let documentFile = home.appendingPathComponent("Documents/important.txt")
    let desktopFile = home.appendingPathComponent("Desktop/important.txt")
    let supportFile = library.appendingPathComponent("Application Support/Important/data.bin")
    let oldTemp = temporary.appendingPathComponent("old.tmp")
    let newTemp = temporary.appendingPathComponent("new.tmp")

    makeFile(appCacheFile, bytes: 2_000_000)
    makeFile(swiftPMFile, bytes: 1_000_000)
    makeFile(homebrewFile, bytes: 1_000_000)
    makeFile(npmFile, bytes: 1_000_000)
    makeFile(logFile, bytes: 500_000)
    makeFile(derivedFile, bytes: 1_000_000)
    makeFile(deviceSupportFile, bytes: 1_000_000)
    makeFile(simCacheFile, bytes: 1_000_000)
    makeFile(simDeviceFile, bytes: 100_000)
    makeFile(documentFile, bytes: 100)
    makeFile(desktopFile, bytes: 100)
    makeFile(supportFile, bytes: 100)
    makeFile(oldTemp, bytes: 800_000, age: 2 * 24 * 60 * 60)
    makeFile(newTemp, bytes: 800_000)

    let targets = CleanupCatalog.targets(home: home, temporaryDirectory: temporary)
    let expectedIDs: Set<String> = [
        "caches", "logs", "temporary", "derivedData",
        "deviceSupport", "simulatorCaches", "packageCaches"
    ]
    check(Set(targets.map(\.id)) == expectedIDs, "catalog is missing expected categories")

    guard let appCaches = targets.first(where: { $0.id == "caches" }),
          let packageCaches = targets.first(where: { $0.id == "packageCaches" }),
          let logs = targets.first(where: { $0.id == "logs" }),
          let temp = targets.first(where: { $0.id == "temporary" }),
          let derived = targets.first(where: { $0.id == "derivedData" }),
          let deviceSupport = targets.first(where: { $0.id == "deviceSupport" }),
          let simulator = targets.first(where: { $0.id == "simulatorCaches" }) else {
        print("Cleanup self-test: FAILED — could not build catalog")
        return false
    }

    check(appCaches.selectedByDefault, "app caches should be selected by default")
    check(!packageCaches.selectedByDefault, "package caches should be off by default")
    check(!deviceSupport.selectedByDefault, "device support should be off by default")
    check(CleanupEngine.scan(appCaches).size > 0, "app cache size should be non-zero")
    check(CleanupEngine.scan(packageCaches).size > 0, "package cache size should be non-zero")
    check(CleanupEngine.scan(temp).size > 0, "old temp size should be non-zero")

    // Cleaning app caches must leave the separately selectable package caches.
    _ = CleanupEngine.clean(CleanupEngine.scan(appCaches))
    check(!fileManager.fileExists(atPath: appCacheFile.path), "app cache was not removed")
    check(fileManager.fileExists(atPath: swiftPMFile.path), "SwiftPM cache removed with app caches")
    check(fileManager.fileExists(atPath: homebrewFile.path), "Homebrew cache removed with app caches")
    check(fileManager.fileExists(atPath: npmFile.path), "npm cache removed with app caches")

    _ = CleanupEngine.clean(CleanupEngine.scan(packageCaches))
    check(!fileManager.fileExists(atPath: swiftPMFile.path), "SwiftPM cache was not removed")
    check(!fileManager.fileExists(atPath: homebrewFile.path), "Homebrew cache was not removed")
    check(!fileManager.fileExists(atPath: npmFile.path), "npm cache was not removed")

    _ = CleanupEngine.clean(CleanupEngine.scan(logs))
    _ = CleanupEngine.clean(CleanupEngine.scan(derived))
    _ = CleanupEngine.clean(CleanupEngine.scan(deviceSupport))
    _ = CleanupEngine.clean(CleanupEngine.scan(simulator))
    _ = CleanupEngine.clean(CleanupEngine.scan(temp))

    check(!fileManager.fileExists(atPath: logFile.path), "log was not removed")
    check(!fileManager.fileExists(atPath: derivedFile.path), "DerivedData was not removed")
    check(!fileManager.fileExists(atPath: deviceSupportFile.path), "device support was not removed")
    check(!fileManager.fileExists(atPath: simCacheFile.path), "simulator cache was not removed")
    check(!fileManager.fileExists(atPath: oldTemp.path), "old temp file was not removed")
    check(fileManager.fileExists(atPath: newTemp.path), "fresh temp file should be kept")

    check(fileManager.fileExists(atPath: caches.path), "caches root should be kept")
    check(fileManager.fileExists(atPath: xcode.appendingPathComponent("DerivedData").path),
          "DerivedData root should be kept")
    check(fileManager.fileExists(atPath: documentFile.path), "Documents file was removed")
    check(fileManager.fileExists(atPath: desktopFile.path), "Desktop file was removed")
    check(fileManager.fileExists(atPath: supportFile.path), "Application Support file was removed")
    check(fileManager.fileExists(atPath: simDeviceFile.path), "simulator device data was removed")

    if failures.isEmpty {
        print("Cleanup self-test: PASS")
        return true
    }
    print("Cleanup self-test: FAILED")
    for failure in failures { print("  - \(failure)") }
    return false
}
