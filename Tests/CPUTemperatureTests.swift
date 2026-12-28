import Foundation
import Testing
@testable import ClipboardStats

struct CPUTemperatureTests {
    typealias Format = CPUTemperatureSensor.Format

    @Test func decodesSMCFormatsAndRejectsMalformedReplies() throws {
        var packet = [UInt8](repeating: 0, count: 80)
        packet[28] = 4
        packet[32...35] = [32, 116, 108, 102] // flt
        let floating = try #require(Format(info: packet))
        packet[48...51] = [58, 16, 66, 66] // 48.516 °C from an M3 Pro
        #expect(floating.celsius(from: packet) == 49)
        #expect(floating.celsius(from: []) == nil)
        packet[28] = 2
        #expect(Format(info: packet) == nil)
        packet[32...35] = [56, 55, 112, 115] // sp78
        let fixed = try #require(Format(info: packet))
        packet[48...49] = [61, 128]
        #expect(fixed.celsius(from: packet) == 62)
        packet[48] = 255
        #expect(fixed.celsius(from: packet) == nil)
        #expect(Format(info: []) == nil)
    }

    @Test(arguments: [Float.nan, .infinity, -1, 0, 7.5, 200])
    func invalidTemperaturesAreUnavailable(value: Float) {
        var reply = [UInt8](repeating: 0, count: 80)
        reply.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: 48, as: Float.self) }
        #expect(Format.float.celsius(from: reply) == nil)
    }

    @Test @MainActor func temperatureIsOptInAndKeepsMenuWidthWhenUnavailable() throws {
        let suite = "ClipboardTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = MenuBarPreferences(defaults: defaults)
        #expect(!preferences.metrics.contains(.temperature))
        preferences.toggle(.temperature)
        let metrics = MenuBarPreferences(defaults: defaults).metrics
        #expect(metrics == [.cpu, .temperature, .memory])
        let missing = MenuBarContent(metrics: metrics, snapshot: SystemSnapshot(), paused: false)
        #expect(missing.title.contains("—°C"))
        for value in [49, 100] {
            let sample = SystemSnapshot(cpuTemperatureCelsius: value)
            let status = MenuBarContent(metrics: metrics, snapshot: sample, paused: false)
            #expect(status.widthSample == missing.widthSample)
            #expect(status.title.count == missing.title.count)
            #expect(status.title.contains("\(value)°C"))
            #expect(status.toolTip.contains("\(value)°C"))
        }
    }
}
