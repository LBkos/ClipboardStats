import IOKit

/// Read-only AppleSMC access, confined to the system sampling task.
final class CPUTemperatureSensor {
    private var connection: io_connect_t = 0
    private var format: Format?
    private var retryAt: ContinuousClock.Instant?

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    func read(at now: ContinuousClock.Instant = .now) -> Int? {
        if let retryAt, now < retryAt { return nil }
        if connection == 0 { connect() }
        guard let format, let reply = request(.read, size: format.size),
              let degrees = format.celsius(from: reply) else {
            // Unsupported hardware, restricted access or a lost connection after wake.
            if connection != 0 { IOServiceClose(connection) }
            connection = 0
            self.format = nil
            retryAt = now + .seconds(30)
            return nil
        }
        retryAt = nil
        return degrees
    }

    private func connect() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var port: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &port) == KERN_SUCCESS else { return }
        connection = port
        if let info = request(.info) { format = Format(info: info) }
    }

    private enum Command: UInt8 { case info = 9, read = 5 }

    // AppleSMC's private 80-byte message uses host-order FourCCs. TCMb is
    // the CPU die average. Use byte offsets to avoid Swift struct padding.
    private func request(_ command: Command, size: UInt8 = 0) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: 80)
        input[0..<4] = ArraySlice("TCMb".utf8.reversed())
        input[28] = size
        input[42] = command.rawValue
        var output = [UInt8](repeating: 0, count: 80)
        var length = output.count
        let status = IOConnectCallStructMethod(connection, 2, &input, 80, &output, &length)
        guard status == KERN_SUCCESS, length == output.count, output[40] == 0 else { return nil }
        return output
    }

    enum Format {
        case float, fixed

        init?(info: [UInt8]) {
            guard info.count == 80, info[29...31].allSatisfy({ $0 == 0 }) else { return nil }
            switch (info[28], String(decoding: info[32...35].reversed(), as: UTF8.self)) {
            case (4, "flt "): self = .float
            case (2, "sp78"): self = .fixed
            default: return nil
            }
        }

        var size: UInt8 { self == .float ? 4 : 2 }

        func celsius(from reply: [UInt8]) -> Int? {
            guard reply.count == 80 else { return nil }
            let value: Float
            switch self {
            case .float:
                value = reply.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 48, as: Float.self) }
            case .fixed:
                value = Float(Int8(bitPattern: reply[48])) + Float(reply[49]) / 256
            }
            // Powered-down sensors can report implausibly low placeholder values.
            guard (15...125).contains(value) else { return nil }
            return Int(value.rounded())
        }
    }
}
