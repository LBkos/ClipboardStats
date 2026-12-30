import Foundation
import Testing
@testable import ClipboardStats

@MainActor
private final class FakeUpdateService: UpdateChecking {
    var automaticChecks = true
    var onAvailability: ((Bool) -> Void)?
    var onReminder: ((String?) -> Void)?
    var starts = 0
    var checks = 0
    var fail = false

    func start() throws {
        starts += 1
        if fail { throw CocoaError(.fileReadNoPermission) }
        onAvailability?(true)
    }

    func check() { checks += 1 }
}

@MainActor
struct UpdateTests {
    @Test func manualChecksWorkWithSchedulingDisabledAndRespectBusyState() {
        let service = FakeUpdateService()
        let model = UpdateViewModel(service: service)
        model.check()
        #expect(service.checks == 0)
        model.start()
        model.start()
        #expect(service.starts == 1 && model.automaticChecks)
        model.setAutomaticChecks(false)
        #expect(!service.automaticChecks && !model.automaticChecks)
        model.check()
        service.onAvailability?(false)
        model.check()
        #expect(service.checks == 1)
        service.onAvailability?(true)
        model.check()
        #expect(service.checks == 2)
    }

    @Test func remindersDoNotStartAnInstallation() {
        let service = FakeUpdateService()
        let model = UpdateViewModel(service: service)
        model.start()
        service.onReminder?("1.10")
        #expect(model.actionTitle == "Update to 1.10…")
        #expect(service.checks == 0)
        service.onReminder?(nil)
        #expect(model.actionTitle == "Check for Updates…")
    }

    @Test func startupFailureAllowsRetryAndKeepsChecksDisabled() {
        let service = FakeUpdateService()
        let model = UpdateViewModel(service: service)
        service.fail = true
        model.start()
        model.check()
        #expect(model.startupError != nil && !model.canCheck && service.checks == 0)
        service.fail = false
        model.start()
        #expect(model.startupError == nil && model.canCheck)
    }

    @Test func demoDoesNotStartUpdater() {
        let app = AppViewModel(demo: true)
        #expect(!app.updates.started && !app.updates.canCheck)
    }

    @Test func distributionRequiresSignedFeedAndArchive() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["SUFeedURL"] as? String == "https://github.com/LBkos/ClipboardStats/releases/latest/download/appcast.xml")
        let key = try #require(plist["SUPublicEDKey"] as? String)
        #expect(Data(base64Encoded: key)?.count == 32)
        for flag in ["SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed",
                     "SURequireFeedBundleIdentifier", "SUEnableAutomaticChecks"] {
            #expect(plist[flag] as? Bool == true)
        }
        #expect(plist["SUAllowsAutomaticUpdates"] as? Bool == false)
        #expect(plist["CFBundleVersion"] as? String == plist["CFBundleShortVersionString"] as? String)
    }
}
