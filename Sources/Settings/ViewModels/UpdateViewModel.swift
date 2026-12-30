import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class UpdateViewModel {
    private let service: any UpdateChecking
    private(set) var started = false
    private(set) var canCheck = false
    private(set) var automaticChecks = false
    private(set) var availableVersion: String?
    private(set) var startupError: String?

    init(service: any UpdateChecking = SparkleUpdateService()) {
        self.service = service
    }

    var actionTitle: String {
        availableVersion.map { "Update to \($0)…" } ?? "Check for Updates…"
    }

    func start() {
        guard !started else { return }
        service.onAvailability = { [weak self] in self?.canCheck = $0 }
        service.onReminder = { [weak self] in self?.availableVersion = $0 }
        do {
            try service.start()
            automaticChecks = service.automaticChecks
            started = true
            startupError = nil
        } catch {
            let log = Logger(subsystem: "local.pasteboard.app", category: "updates")
            log.error("Could not start updater, code \((error as NSError).code)")
            canCheck = false
            startupError = "Updates unavailable. Open Pasteboard from Applications or download the latest release."
        }
    }

    func setAutomaticChecks(_ enabled: Bool) {
        guard started else { return }
        service.automaticChecks = enabled
        automaticChecks = service.automaticChecks
    }

    func check() {
        guard started, canCheck else { return }
        service.check()
    }
}
