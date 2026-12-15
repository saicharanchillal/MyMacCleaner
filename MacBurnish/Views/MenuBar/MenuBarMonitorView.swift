import SwiftUI

struct MenuBarMonitorView: View {
    @Bindable var store: MacBurnishStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                SidebarSymbolIcon(
                    systemImage: "gauge.with.dots.needle.67percent",
                    tint: .blue,
                    size: 28
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text("MacBurnish")
                        .font(.headline)
                    Text("Health \(store.monitor.healthScore)/100 · \(store.monitor.thermalLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                metricTile(
                    title: "Storage",
                    value: ByteFormat.compact(from: store.monitor.diskFreeBytes),
                    caption: "available",
                    ratio: store.monitor.diskUsedRatio,
                    tint: store.monitor.diskUsedRatio > 0.85 ? .orange : .blue
                )
                metricTile(
                    title: "Memory",
                    value: "\(Int(store.monitor.memoryUsedRatio * 100))%",
                    caption: ByteFormat.compact(from: store.monitor.memoryUsedBytes),
                    ratio: store.monitor.memoryUsedRatio,
                    tint: store.monitor.memoryUsedRatio > 0.82 ? .orange : .indigo
                )
                metricTile(
                    title: "CPU",
                    value: "\(Int(store.monitor.cpuUsage * 100))%",
                    caption: store.monitor.uptimeText,
                    ratio: store.monitor.cpuUsage,
                    tint: store.monitor.cpuUsage > 0.75 ? .red : .teal
                )
                if let batt = store.monitor.batteryPercent {
                    metricTile(
                        title: "Battery",
                        value: "\(Int(batt * 100))%",
                        caption: store.monitor.isCharging ? "Charging" : store.monitor.batteryCondition,
                        ratio: batt,
                        tint: batt < 0.2 ? .red : .green
                    )
                } else {
                    metricTile(
                        title: "Power",
                        value: "AC",
                        caption: "Connected",
                        ratio: 1.0,
                        tint: .green
                    )
                }
            }

            HStack {
                Label(
                    "\(ByteFormat.compact(from: Int64(store.monitor.networkDownBytesPerSec)))/s",
                    systemImage: "arrow.down"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                Spacer()
                Label(
                    "\(ByteFormat.compact(from: Int64(store.monitor.networkUpBytesPerSec)))/s",
                    systemImage: "arrow.up"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }

            Divider()

            AppleGlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        Task { await store.runMaintenanceTask(id: "ram") }
                    } label: {
                        Label("Free Memory", systemImage: "memorychip")
                            .frame(maxWidth: .infinity)
                    }
                    .appleGlassButton(prominent: false)

                    Button {
                        #if os(macOS)
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                        #endif
                    } label: {
                        Text("Open App")
                            .frame(maxWidth: .infinity)
                    }
                    .appleGlassButton(prominent: true)
                }
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func metricTile(title: String, value: String, caption: String, ratio: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            ProgressView(value: min(1, max(0, ratio)))
                .tint(tint)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
