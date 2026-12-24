import AppKit

@MainActor
enum ClipboardDemo {
    static func sampleItems(thumbnailCache: ThumbnailCache) -> [ClipItem] {
        let now = Date()
        var demo: [ClipItem] = [
            ClipItem(kind: .text,
                     text: "https://developer.apple.com/design/human-interface-guidelines/menus",
                     date: now.addingTimeInterval(-38),
                     pinned: true,
                     appName: "Safari",
                     appBundleID: "com.apple.Safari"),
            ClipItem(kind: .text,
                     text: """
                     final class SystemMonitor {
                         func sample() -> SystemSnapshot {
                             let cpu = sampleCPU()
                             let memory = sampleMemory()
                             return SystemSnapshot(cpu: cpu, memory: memory)
                         }
                     }
                     """,
                     date: now.addingTimeInterval(-95),
                     appName: "Xcode",
                     appBundleID: "com.apple.dt.Xcode"),
            ClipItem(kind: .files,
                     files: ["/Users/you/Desktop/Design review.pdf",
                             "/Users/you/Desktop/menubar-spec.png"],
                     date: now.addingTimeInterval(-240),
                     appName: "Finder",
                     appBundleID: "com.apple.finder"),
            ClipItem(kind: .text,
                     text: "Remember: the popover should feel like a natural extension of the menu bar, not a separate window.",
                     date: now.addingTimeInterval(-410),
                     appName: "Notes",
                     appBundleID: "com.apple.Notes"),
            ClipItem(kind: .text,
                     text: "brew install --cask stats",
                     date: now.addingTimeInterval(-780),
                     appName: "Terminal",
                     appBundleID: "com.apple.Terminal")
        ]

        demo.insert(makeDemoImageItem(date: now.addingTimeInterval(-170), thumbnailCache: thumbnailCache), at: 2)
        return demo
    }

    private static func makeDemoImageItem(date: Date, thumbnailCache: ThumbnailCache) -> ClipItem {
        let size = NSSize(width: 720, height: 440)
        let image = NSImage(size: size, flipped: false) { bounds in
            NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.14, alpha: 1).setFill()
            bounds.fill()

            if let gradient = NSGradient(colors: [
                NSColor(calibratedRed: 0.30, green: 0.36, blue: 0.96, alpha: 1),
                NSColor(calibratedRed: 0.70, green: 0.30, blue: 0.88, alpha: 1)
            ]) {
                let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 36, dy: 36),
                                        xRadius: 26, yRadius: 26)
                gradient.draw(in: card, angle: -32)
            }

            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 34, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            ("System Monitor" as NSString).draw(at: NSPoint(x: 84, y: 320),
                                                withAttributes: titleAttributes)

            let subtitleAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 16, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.75)
            ]
            ("CPU · Memory · Disk · Network" as NSString).draw(at: NSPoint(x: 86, y: 290),
                                                               withAttributes: subtitleAttributes)

            for index in 0..<3 {
                let rect = NSRect(x: 86 + CGFloat(index) * 64,
                                  y: 150 + CGFloat(index % 2) * 34,
                                  width: 44,
                                  height: 70 + CGFloat(index) * 22)
                NSColor.white.withAlphaComponent(0.85).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
            }
            return true
        }
        let item = ClipItem(kind: .image, date: date, appName: "Screenshot",
                            appBundleID: "com.apple.screencaptureui")
        thumbnailCache.insertDemo(image, for: item.id)
        return item
    }
}
