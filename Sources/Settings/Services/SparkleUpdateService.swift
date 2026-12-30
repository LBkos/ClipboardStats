import Combine
import OSLog
import Sparkle

@MainActor
protocol UpdateChecking: AnyObject {
    var automaticChecks: Bool { get set }
    var onAvailability: ((Bool) -> Void)? { get set }
    var onReminder: ((String?) -> Void)? { get set }
    func start() throws
    func check()
}

@MainActor
final class SparkleUpdateService: NSObject, UpdateChecking, SPUUpdaterDelegate, @MainActor SPUStandardUserDriverDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: self
    )
    private var observation: AnyCancellable?
    var onAvailability: ((Bool) -> Void)?
    var onReminder: ((String?) -> Void)?

    var automaticChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    func start() throws {
        let updater = controller.updater
        try updater.start()
        observation = updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] in self?.onAvailability?($0) }
    }

    func check() {
        controller.updater.checkForUpdates()
    }

    // A background menu bar utility should not interrupt typing in another app.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate { onReminder?(update.displayVersionString) }
    }

    func standardUserDriverWillFinishUpdateSession() {
        onReminder?(nil)
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        let failure = error as NSError
        if failure.domain == SUSparkleErrorDomain,
           failure.code == Int(SUError.noUpdateError.rawValue)
            || failure.code == Int(SUError.installationCanceledError.rawValue) { return }
        let log = Logger(subsystem: "local.pasteboard.app", category: "updates")
        log.error("Update check or download failed, code \(failure.code)")
    }
}
