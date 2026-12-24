import Foundation
import Observation

@MainActor
@Observable
final class CleanupViewModel {
    private enum Phase {
        case idle, scanning, reviewing, confirming, cleaning
    }

    private let service: CleanupService?
    private var phase = Phase.idle
    private var isPresented = false
    private var result: CleanupResult?
    private(set) var categories: [CleanupCategory]

    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var plans: [String: CleanupPlan] = [:]
    @ObservationIgnored private var selection: [String: Bool] = [:]

    init(demo: Bool, home: URL = FileManager.default.homeDirectoryForCurrentUser,
         temporaryDirectory: URL = FileManager.default.temporaryDirectory) {
        service = demo ? nil : CleanupService(home: home, temporaryDirectory: temporaryDirectory)
        categories = demo ? CleanupCategory.samples : []
    }

    deinit { scanTask?.cancel() }

    var isDemo: Bool { service == nil }
    var isScanning: Bool { phase == .scanning }
    var isCleaning: Bool { phase == .cleaning }
    var isConfirming: Bool { phase == .confirming }
    var lastFreed: Int64? { result?.freed }
    var lastFailures: Int { result?.failures ?? 0 }
    var canScan: Bool { !isDemo && isPresented && (phase == .idle || phase == .reviewing) }
    var canSelect: Bool { phase == .reviewing && result == nil }
    var canRequestCleanup: Bool { canSelect && selectedTotal > 0 }
    var allSelected: Bool { !categories.isEmpty && categories.allSatisfy(\.selected) }
    var selectedTotal: Int64 { categories.reduce(0) { $0 + ($1.selected ? $1.size : 0) } }

    func open() {
        guard !isPresented else { return }
        isPresented = true
        if canScan { startScan() }
    }

    func close() {
        guard isPresented else { return }
        isPresented = false
        scanTask?.cancel()
        scanTask = nil
        plans.removeAll()
        if !isDemo { categories.removeAll() }
        // Confirmed deletion runs to completion even if a transient popover
        // closes. Reopening attaches to the same operation and its result.
        guard !isCleaning else { return }
        selection.removeAll()
        result = nil
        phase = .idle
    }

    func toggle(_ id: String) {
        guard canSelect, let index = categories.firstIndex(where: { $0.id == id }) else { return }
        categories[index].selected.toggle()
        selection[id] = categories[index].selected
    }

    func setAll(_ selected: Bool) {
        guard canSelect else { return }
        for index in categories.indices {
            categories[index].selected = selected
            selection[categories[index].id] = selected
        }
    }

    func rescan() {
        guard canScan else { return }
        result = nil
        startScan()
    }

    private func startScan() {
        guard let service else { return }
        phase = .scanning
        plans.removeAll()
        scanTask = Task(priority: .utility) { [weak self] in
            guard let review = await service.review(), !Task.isCancelled, let self else { return }
            self.categories = review.categories.map { category in
                var row = category
                row.selected = self.selection[row.id] ?? row.selected
                return row
            }
            self.plans = review.plans
            self.phase = .reviewing
            self.scanTask = nil
        }
    }

    func requestCleanup() {
        guard canRequestCleanup else { return }
        phase = .confirming
    }

    func cancelConfirmation() {
        guard isConfirming else { return }
        phase = .reviewing
    }

    func confirmDeletion() {
        guard isConfirming, let service else { return }
        let approved = categories.filter(\.selected).compactMap { plans[$0.id] }
        phase = .cleaning
        plans.removeAll()
        Task(priority: .userInitiated) { [weak self] in
            let result = await service.clean(approved)
            guard let self else { return }
            self.result = result
            self.phase = .idle
            if self.isPresented { self.startScan() }
        }
    }
}
