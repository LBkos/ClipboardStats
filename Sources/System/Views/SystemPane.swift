import SwiftUI

struct SystemPane: View {
    let viewModel: SystemViewModel
    let reviewStorage: () -> Void

    private var snapshot: SystemSnapshot { viewModel.snapshot }

    var body: some View {
        ScrollView {
            VStack(spacing: 9) {
                cpuCard
                memoryCard
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 9),
                        GridItem(.flexible(), spacing: 9)
                    ],
                    spacing: 9
                ) {
                    diskCard
                    networkCard
                    uptimeCard
                    batteryCard
                }
                storageCard
            }
            .padding(.horizontal, 12)
            .padding(.top, 11)
            .padding(.bottom, 12)
        }
    }

    private var cpuCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    Image(systemName: "cpu")
                        .font(.system(size: 8.5))
                    Text("CPU")
                        .font(.system(size: 9, weight: .semibold))
                        .kerning(0.5)
                    Spacer(minLength: 0)
                    Text("\(snapshot.coreCount) cores · load \(String(format: "%.2f", snapshot.loadAverage))")
                        .font(.system(size: 9))
                }
                .foregroundStyle(.secondary)

                HStack(alignment: .center, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(viewModel.cpuPercent)")
                            .font(.system(size: 30, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("%")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 75, alignment: .leading)

                    Sparkline(values: viewModel.cpuHistory, color: Theme.cpu)
                        .frame(height: 44)
                }

                HStack {
                    Text("User \(Int((snapshot.cpuUser * 100).rounded()))%  ·  System \(Int((snapshot.cpuSystem * 100).rounded()))%")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label(snapshot.cpuTemperatureCelsius.map { "\($0)°C" } ?? "—",
                          systemImage: "thermometer.medium")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .help(snapshot.cpuTemperatureCelsius == nil ? "CPU temperature unavailable" : "Average CPU temperature")
                }
            }
        }
    }

    private var memoryCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "memorychip")
                        .font(.system(size: 8.5))
                    Text("MEMORY")
                        .font(.system(size: 9, weight: .semibold))
                        .kerning(0.5)
                    Spacer(minLength: 0)
                    Text("\(formatBytes(snapshot.memoryUsed)) of \(formatBytes(snapshot.memoryTotal))")
                        .font(.system(size: 9))
                }
                .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(viewModel.memoryPercent)")
                        .font(.system(size: 23, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("%")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if snapshot.swapUsed > 0 {
                        Text("Swap \(formatBytes(snapshot.swapUsed))")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                    }
                }

                MeterBar(fraction: snapshot.memoryFraction, color: Theme.memory)

                HStack(alignment: .top, spacing: 6) {
                    MetricLabel(title: "Active", value: formatBytes(snapshot.memoryActive))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MetricLabel(title: "Wired", value: formatBytes(snapshot.memoryWired))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MetricLabel(title: "Compressed", value: formatBytes(snapshot.memoryCompressed))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MetricLabel(title: "Cached", value: formatBytes(snapshot.memoryCached))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 1)
            }
        }
    }

    private var diskCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                cardHeader("Disk", icon: "internaldrive")
                Text("\(formatBytes(snapshot.diskUsed, style: .file)) used")
                    .font(.system(size: 11.5, weight: .semibold))
                MeterBar(fraction: snapshot.diskFraction, color: Theme.disk)
                Text("\(formatBytes(viewModel.freeDisk, style: .file)) free of \(formatBytes(snapshot.diskTotal, style: .file))")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(minHeight: 58, alignment: .topLeading)
        }
    }

    private var networkCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                cardHeader("Network", icon: "network")
                rateRow(icon: "arrow.down", value: formatRate(snapshot.netDown))
                rateRow(icon: "arrow.up", value: formatRate(snapshot.netUp))
            }
            .frame(minHeight: 58, alignment: .topLeading)
        }
    }

    private var uptimeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                cardHeader("Uptime", icon: "clock")
                Text(formatUptime(snapshot.uptime))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("Load average \(String(format: "%.2f", snapshot.loadAverage))")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 58, alignment: .topLeading)
        }
    }

    private var batteryCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                cardHeader("Battery", icon: viewModel.batterySymbol)
                if let battery = snapshot.battery {
                    Text("\(battery.percent)%")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(battery.percent <= 20 && !battery.isCharging ? Color.orange : Color.primary)
                    Text(viewModel.batteryStatus)
                        .font(.system(size: 8.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("AC power")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text(viewModel.batteryStatus)
                        .font(.system(size: 8.5))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 58, alignment: .topLeading)
        }
    }

    private var storageCard: some View {
        Card {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
                    .glassEffect(.regular.tint(Theme.accent.opacity(0.18)), in: Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text("STORAGE CLEANUP")
                        .font(.system(size: 8.5, weight: .semibold))
                        .kerning(0.5)
                        .foregroundStyle(.secondary)
                    Text("Reclaim cache & build space")
                        .font(.system(size: 11.5, weight: .semibold))
                }

                Spacer(minLength: 4)

                Button {
                    reviewStorage()
                } label: {
                    Text("Review…")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .contentShape(Capsule())
                        .glassEffect(.regular.interactive(), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func cardHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8.5))
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .kerning(0.5)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
    }

    private func rateRow(icon: String, value: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Theme.network)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
            Spacer(minLength: 0)
        }
    }
}
