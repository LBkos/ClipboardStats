import Foundation
import Observation

@MainActor
@Observable
final class MenuBarPreferences {
    private(set) var metrics: Set<MenuMetric>
    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        let stored = defaults?.stringArray(forKey: "menuMetrics") ?? []
        let selected = Set(stored.compactMap(MenuMetric.init(rawValue:)))
        if !selected.isEmpty {
            metrics = selected
        } else {
            switch defaults?.string(forKey: "menuBarMode") {
            case "cpu": metrics = [.cpu]
            case "memory": metrics = [.memory]
            default: metrics = [.cpu, .memory]
            }
        }
    }

    func toggle(_ metric: MenuMetric) {
        if metrics.contains(metric) {
            guard metrics.count > 1 else { return }
            metrics.remove(metric)
        } else {
            metrics.insert(metric)
        }
        defaults?.set(metrics.map(\.rawValue), forKey: "menuMetrics")
    }
}
