import Foundation

enum MenuMetric: String, CaseIterable {
    case cpu = "CPU"
    case memory = "Memory"
    case network = "Network speed"

    var widthSample: String {
        self == .network ? "↓999M ↑999M" : "100%"
    }

    func display(_ sample: SystemSnapshot) -> String {
        switch self {
        case .cpu: return Self.percent(sample.cpuUsage)
        case .memory: return Self.percent(sample.memoryFraction)
        case .network: return "↓" + Self.rate(sample.netDown) + " ↑" + Self.rate(sample.netUp)
        }
    }

    private static func percent(_ value: Double) -> String {
        padded(String(Int((value * 100).rounded()))) + "%"
    }

    private static func padded(_ digits: String) -> String {
        String(repeating: "\u{2007}", count: max(0, 3 - digits.count)) + digits
    }

    static func rate(_ bytes: Double) -> String {
        var value = bytes.isFinite ? max(0, bytes) : 0
        for suffix in ["B", "K", "M", "G", "T"] {
            if value < 999.5 || suffix == "T" {
                let digits = value > 0 && value < 9.95 && suffix != "B"
                    ? String(format: "%.1f", value)
                    : String(Int(min(999, value.rounded())))
                return padded(digits) + suffix
            }
            value /= 1024
        }
        return "  0B"
    }
}
