import Foundation

/// Filesystem access lives outside the UI actor. Independent categories can
/// be measured concurrently, but deletions are serialized for each session.
actor CleanupService {
    private let home: URL
    private let temporaryDirectory: URL

    init(home: URL, temporaryDirectory: URL) {
        self.home = home
        self.temporaryDirectory = temporaryDirectory
    }

    func review() async -> CleanupReview? {
        guard !Task.isCancelled else { return nil }
        let targets = CleanupCatalog.targets(home: home, temporaryDirectory: temporaryDirectory)
        let now = Date()
        return await withTaskGroup(of: (String, CleanupPlan).self) { group in
            for target in targets {
                group.addTask { (target.id, CleanupEngine.scan(target, now: now)) }
            }

            var plans: [String: CleanupPlan] = [:]
            for await (id, plan) in group {
                if Task.isCancelled { return nil }
                plans[id] = plan
            }
            guard !Task.isCancelled else { return nil }
            let categories = targets.map {
                CleanupCategory(target: $0, size: plans[$0.id]?.size ?? 0)
            }
            return CleanupReview(categories: categories, plans: plans)
        }
    }

    func clean(_ plans: [CleanupPlan]) -> CleanupResult {
        var freed: Int64 = 0
        var failures = 0
        for plan in plans {
            let result = CleanupEngine.clean(plan)
            freed += result.freed
            failures += result.failures
        }
        return CleanupResult(freed: freed, failures: failures)
    }
}
