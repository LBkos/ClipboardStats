// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ClipboardStats",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "ClipboardStats", path: "Sources"),
        .testTarget(name: "ClipboardStatsTests", dependencies: ["ClipboardStats"], path: "Tests")
    ],
    swiftLanguageModes: [.v6]
)
