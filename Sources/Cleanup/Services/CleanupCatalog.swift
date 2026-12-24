import Foundation

enum CleanupCatalog {
    static let packageCacheNames: Set<String> = ["org.swift.swiftpm", "Homebrew", "CocoaPods"]

    /// Builds the entire allow-list. `home` and `temporaryDirectory` are
    /// injectable so the self-test can exercise the real logic on fake folders.
    static func targets(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                        temporaryDirectory: URL = FileManager.default.temporaryDirectory) -> [CleanupTarget] {
        let fileManager = FileManager.default
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let caches = library.appendingPathComponent("Caches", isDirectory: true)
        let developer = library.appendingPathComponent("Developer", isDirectory: true)
        let xcode = developer.appendingPathComponent("Xcode", isDirectory: true)

        func exists(_ url: URL) -> Bool {
            fileManager.fileExists(atPath: url.path)
        }

        var targets: [CleanupTarget] = []

        func add(id: String,
                 title: String,
                 detail: String,
                 urls: [URL],
                 minimumAge: TimeInterval? = nil,
                 excludedNames: Set<String> = [],
                 selectedByDefault: Bool = true) {
            let present = urls.filter(exists)
            guard !present.isEmpty else { return }
            targets.append(CleanupTarget(id: id,
                                         title: title,
                                         detail: detail,
                                         urls: present,
                                         minimumAge: minimumAge,
                                         excludedNames: excludedNames,
                                         selectedByDefault: selectedByDefault))
        }

        add(id: "caches",
            title: "Application caches",
            detail: "Temporary files apps can rebuild.",
            urls: [caches],
            excludedNames: packageCacheNames)

        add(id: "logs",
            title: "Logs",
            detail: "App crash and diagnostic logs.",
            urls: [library.appendingPathComponent("Logs", isDirectory: true)])

        add(id: "temporary",
            title: "Temporary files",
            detail: "Your temp files older than 24 hours.",
            urls: [temporaryDirectory],
            minimumAge: 24 * 60 * 60)

        add(id: "derivedData",
            title: "Xcode DerivedData",
            detail: "Build intermediates; projects rebuild.",
            urls: [xcode.appendingPathComponent("DerivedData", isDirectory: true)],
            selectedByDefault: false)

        let deviceSupportNames = [
            "iOS DeviceSupport",
            "watchOS DeviceSupport",
            "tvOS DeviceSupport",
            "visionOS DeviceSupport"
        ]
        add(id: "deviceSupport",
            title: "Xcode device support",
            detail: "Debug symbols rebuilt when a device reconnects.",
            urls: deviceSupportNames.map { xcode.appendingPathComponent($0, isDirectory: true) },
            selectedByDefault: false)

        add(id: "simulatorCaches",
            title: "Simulator caches",
            detail: "Runtime caches; simulator apps and data stay.",
            urls: [developer
                .appendingPathComponent("CoreSimulator", isDirectory: true)
                .appendingPathComponent("Caches", isDirectory: true)],
            selectedByDefault: false)

        add(id: "packageCaches",
            title: "Package manager caches",
            detail: "SwiftPM, Homebrew, CocoaPods and npm downloads.",
            urls: [
                caches.appendingPathComponent("org.swift.swiftpm", isDirectory: true),
                caches.appendingPathComponent("Homebrew", isDirectory: true),
                caches.appendingPathComponent("CocoaPods", isDirectory: true),
                home.appendingPathComponent(".npm", isDirectory: true)
                    .appendingPathComponent("_cacache", isDirectory: true)
            ],
            selectedByDefault: false)

        return targets
    }
}
