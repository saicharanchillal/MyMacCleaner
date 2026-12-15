import SwiftUI
import Charts

struct PerformanceView: View {
    @Bindable var store: MacBurnishStore
    @State private var activeTab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("View", selection: $activeTab) {
                    Text("Overview & Tasks").tag(0)
                    Text("Login Items (\(store.loginItems.count))").tag(1)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                GlassStatusPill(
                    text: store.monitor.thermalLabel,
                    color: store.monitor.thermalLabel == "Nominal" ? .green : .orange,
                    systemImage: store.monitor.thermalLabel == "Nominal" ? "checkmark.circle.fill" : "thermometer.high"
                )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            if activeTab == 0 {
                overviewAndTasks
            } else {
                loginItemsView
            }
        }
        .task {
            if !store.loginItemsLoaded {
                await store.loadLoginItems()
            }
        }
    }

    private var overviewAndTasks: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Live Swift Charts Telemetry Row
                HStack(spacing: 12) {
                    telemetryChartCard(
                        title: "CPU Usage",
                        value: "\(Int(store.monitor.cpuUsage * 100))%",
                        subtitle: "Uptime \(store.monitor.uptimeText)",
                        samples: store.monitor.cpuHistory,
                        tint: .teal
                    )
                    telemetryChartCard(
                        title: "Memory Pressure",
                        value: "\(Int(store.monitor.memoryUsedRatio * 100))%",
                        subtitle: "\(ByteFormat.compact(from: store.monitor.memoryUsedBytes)) of \(ByteFormat.compact(from: store.monitor.memoryTotalBytes))",
                        samples: store.monitor.ramHistory,
                        tint: .indigo
                    )
                }

                // Native macOS Gauge Summary Strip
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                    gaugeCard(
                        title: "Storage",
                        value: ByteFormat.compact(from: store.monitor.diskFreeBytes),
                        caption: "available of \(ByteFormat.compact(from: store.monitor.diskTotalBytes))",
                        ratio: store.monitor.diskUsedRatio,
                        tint: store.monitor.diskUsedRatio > 0.85 ? .orange : .blue
                    )
                    gaugeCard(
                        title: "Active Memory",
                        value: ByteFormat.compact(from: store.monitor.memoryActiveBytes),
                        caption: "Wired \(ByteFormat.compact(from: store.monitor.memoryWiredBytes)) · Comp \(ByteFormat.compact(from: store.monitor.memoryCompressedBytes))",
                        ratio: store.monitor.memoryUsedRatio,
                        tint: .indigo
                    )
                    if let batt = store.monitor.batteryPercent {
                        gaugeCard(
                            title: "Battery",
                            value: "\(Int(batt * 100))%",
                            caption: store.monitor.isCharging ? "Charging" : store.monitor.batteryCondition,
                            ratio: batt,
                            tint: batt < 0.2 ? .red : .green
                        )
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Network Throughput")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Label("\(ByteFormat.compact(from: Int64(store.monitor.networkDownBytesPerSec)))/s", systemImage: "arrow.down")
                                .font(.callout.weight(.semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                            Label("\(ByteFormat.compact(from: Int64(store.monitor.networkUpBytesPerSec)))/s", systemImage: "arrow.up")
                                .font(.callout.weight(.semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                        Text("Real-time interface activity")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
                    .appleSurfaceCard(padding: 14)
                }

                // Maintenance Tasks
                VStack(alignment: .leading, spacing: 10) {
                    Text("Maintenance Tasks")
                        .font(.headline)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 12)], spacing: 12) {
                        ForEach(store.maintenanceTasks) { task in
                            HStack(alignment: .top, spacing: 12) {
                                SidebarSymbolIcon(
                                    systemImage: task.systemImage,
                                    tint: task.requiresAdmin ? .indigo : .blue,
                                    size: 30
                                )
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(task.title)
                                            .font(.callout.weight(.semibold))
                                        if task.requiresAdmin {
                                            Image(systemName: "lock.fill")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .help("Requires administrator authentication")
                                        }
                                    }
                                    Text(task.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let last = task.lastStatus {
                                        Text(last)
                                            .font(.caption2)
                                            .foregroundStyle(Color.accentColor)
                                            .padding(.top, 2)
                                    }
                                }
                                Spacer(minLength: 8)
                                Button {
                                    Task { await store.runMaintenanceTask(id: task.id) }
                                } label: {
                                    if task.isRunning {
                                        ProgressView()
                                            .controlSize(.small)
                                    } else {
                                        Text("Run")
                                    }
                                }
                                .appleGlassButton(prominent: false)
                                .controlSize(.small)
                                .disabled(task.isRunning)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .appleSurfaceCard(padding: 14)
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func telemetryChartCard(
        title: String,
        value: String,
        subtitle: String,
        samples: [Double],
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                Spacer()
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }

            Chart {
                ForEach(Array(samples.enumerated()), id: \.offset) { index, value in
                    AreaMark(
                        x: .value("Sample", index),
                        y: .value(title, value * 100)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [tint.opacity(0.28), tint.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Sample", index),
                        y: .value(title, value * 100)
                    )
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)
                }
            }
            .chartYScale(domain: 0...100)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) { value in
                    AxisGridLine().foregroundStyle(.quaternary)
                    AxisValueLabel {
                        if let intVal = value.as(Int.self) {
                            Text("\(intVal)%").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .frame(height: 92)
        }
        .frame(maxWidth: .infinity)
        .appleSurfaceCard(padding: 14)
    }

    private func gaugeCard(title: String, value: String, caption: String, ratio: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.headline)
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
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .appleSurfaceCard(padding: 14)
    }

    private var loginItemsView: some View {
        VStack(spacing: 0) {
            if store.loginItems.isEmpty {
                NativeEmptyStateView(
                    systemImage: "person.badge.clock",
                    title: "No Login Items Found",
                    message: "User LaunchAgents and system daemons appear here."
                )
            } else {
                List(store.loginItems) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.isEnabled ? "checkmark.circle.fill" : "pause.circle")
                            .foregroundStyle(item.isEnabled ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.label)
                                    .font(.callout.weight(.medium))
                                StatusPill(text: item.scope, color: .secondary)
                                if item.keepAlive {
                                    StatusPill(text: "KeepAlive", color: .orange)
                                }
                            }
                            Text(item.program)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button {
                            MacActions.revealInFinder(item.plistURL)
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)

                Divider()

                HStack(spacing: 12) {
                    Text("To toggle macOS Background Items directly, use System Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Login Items Settings") {
                        MacActions.openURL("x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
                    }
                    .appleGlassButton(prominent: false)
                }
                .floatingGlassBar()
            }
        }
    }
}
