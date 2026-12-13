import SwiftUI

struct SmartCareView: View {
    @Bindable var store: PureMacStore

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                heroSection

                AppleGlassGroup(spacing: 12) {
                    LazyVGrid(columns: columns, spacing: 12) {
                        summaryCard(
                            module: .cleanup,
                            headline: cleanupHeadline,
                            detail: "System, coding, terminal, and AI caches",
                            status: store.cleanupPhase == .completed ? "Ready" : nil,
                            statusColor: .teal
                        )
                        summaryCard(
                            module: .protection,
                            headline: protectionHeadline,
                            detail: "Launch agents, daemons, and privacy traces",
                            status: store.threatFindings.isEmpty ? (store.protectionPhase == .completed ? "Clear" : nil) : "Review",
                            statusColor: store.threatFindings.isEmpty ? .green : .orange
                        )
                        summaryCard(
                            module: .performance,
                            headline: "\(Int(store.monitor.memoryUsedRatio * 100))% Memory",
                            detail: "\(store.loginItems.count) login and background items",
                            status: store.monitor.thermalLabel,
                            statusColor: store.monitor.memoryUsedRatio > 0.85 ? .orange : .green
                        )
                        summaryCard(
                            module: .applications,
                            headline: store.appsPhase == .completed ? "\(store.installedApps.count) Apps" : "Not scanned",
                            detail: appsDetail,
                            status: store.homebrewUpdates.isEmpty ? nil : "\(store.homebrewUpdates.count) updates",
                            statusColor: .blue
                        )
                        summaryCard(
                            module: .myClutter,
                            headline: store.clutterPhase == .completed ? ByteFormat.compact(from: store.clutterTotalBytes) : "Not scanned",
                            detail: clutterDetail,
                            status: nil,
                            statusColor: .orange
                        )
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 960)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            if store.settings.totalReclaimedAllTime > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Total space reclaimed:")
                        .foregroundStyle(.secondary)
                    Text(ByteFormat.string(from: store.settings.totalReclaimedAllTime))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if let date = store.settings.lastSmartCareDate {
                        Text("· Last scan \(ByteFormat.relativeDate(date))")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .font(.callout)
                .floatingGlassBar()
            }
        }
    }

    // MARK: - Hero Section

    @ViewBuilder
    private var heroSection: some View {
        VStack(spacing: 18) {
            switch store.smartCarePhase {
            case .idle:
                PrecisionRingGauge(
                    progress: Double(store.monitor.healthScore) / 100.0,
                    lineWidth: 10,
                    tint: healthTint,
                    size: 136
                ) {
                    AnyView(
                        VStack(spacing: 2) {
                            Text("\(store.monitor.healthScore)")
                                .font(.system(size: 38, weight: .semibold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text("Health")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    )
                }
                .padding(12)
                .appleGlassCircle(interactive: true)

                VStack(spacing: 6) {
                    Text(store.monitor.chipOrHostName)
                        .font(.largeTitle.weight(.semibold))
                    Text("\(ByteFormat.compact(from: store.monitor.diskFreeBytes)) available of \(ByteFormat.compact(from: store.monitor.diskTotalBytes)) · \(store.monitor.macOSVersionText)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Button {
                    Task { await store.runSmartCareScan() }
                } label: {
                    Label("Run Smart Care Scan", systemImage: "magnifyingglass")
                        .padding(.horizontal, 8)
                }
                .appleGlassButton(prominent: true)
                .controlSize(.large)

            case .scanning(let progress, let status):
                PrecisionRingGauge(
                    progress: progress,
                    lineWidth: 10,
                    tint: .blue,
                    size: 136
                ) {
                    AnyView(
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.trianglehead.2.clockwise")
                                .font(.title2)
                                .foregroundStyle(.blue)
                                .symbolEffect(.rotate, isActive: true)
                            Text("\(Int(progress * 100))%")
                                .font(.headline)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    )
                }
                .padding(12)
                .appleGlassCircle()

                VStack(spacing: 6) {
                    Text("Scanning Your Mac…")
                        .font(.title.weight(.semibold))
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: progress)
                    .frame(maxWidth: 320)

            case .completed, .cleaned:
                let reclaimable = store.smartCareReclaimableBytes
                PrecisionRingGauge(
                    progress: reclaimable > 0 ? 0.85 : 1.0,
                    lineWidth: 10,
                    tint: reclaimable > 0 ? .blue : .green,
                    size: 136
                ) {
                    AnyView(
                        VStack(spacing: 2) {
                            if reclaimable > 0 {
                                Text(ByteFormat.compact(from: reclaimable))
                                    .font(.title2.weight(.semibold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                Text("Reclaimable")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 38, weight: .semibold))
                                    .foregroundStyle(.green)
                                    .symbolEffect(.bounce, value: store.smartCarePhase)
                            }
                        }
                    )
                }
                .padding(12)
                .appleGlassCircle(interactive: true)

                VStack(spacing: 6) {
                    Text(reclaimable > 0 ? "Review Complete" : "Your Mac is in Great Shape")
                        .font(.largeTitle.weight(.semibold))
                    Text(reclaimable > 0
                         ? "Safe-to-remove caches, logs, and redundant files are ready to clean."
                         : "No urgent cleanup or security issues were detected.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if reclaimable > 0 {
                        let allItems = store.cleanupCategories.flatMap(\.items)
                        let safeBytes = allItems.filter { SafetyAdvisor.assess(cleanItem: $0).level == .safe }.reduce(0) { $0 + $1.sizeBytes }
                        let reviewCount = allItems.filter { SafetyAdvisor.assess(cleanItem: $0).level != .safe }.count
                        AppleGlassGroup(spacing: 8) {
                            HStack(spacing: 8) {
                                GlassStatusPill(
                                    text: "\(ByteFormat.compact(from: safeBytes)) recommended safe",
                                    color: .green,
                                    systemImage: "checkmark.circle.fill"
                                )
                                if reviewCount > 0 {
                                    GlassStatusPill(
                                        text: "\(reviewCount) \(reviewCount == 1 ? "item needs" : "items need") review",
                                        color: .orange,
                                        systemImage: "exclamationmark.triangle.fill"
                                    )
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }

                AppleGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        if store.cleanupSelectedBytes > 0 {
                            Button {
                                Task { await store.executeCleanup() }
                            } label: {
                                Label("Clean \(ByteFormat.compact(from: store.cleanupSelectedBytes))", systemImage: "trash")
                            }
                            .appleGlassButton(prominent: true)
                            .controlSize(.large)
                        }
                        Button {
                            Task { await store.runSmartCareScan() }
                        } label: {
                            Label("Scan Again", systemImage: "arrow.clockwise")
                        }
                        .appleGlassButton(prominent: store.cleanupSelectedBytes == 0)
                        .controlSize(.large)
                    }
                }

            case .cleaning(let progress, let status):
                ProgressView(value: progress)
                    .frame(maxWidth: 320)
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)

            case .failed(let message):
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Try Again") {
                    Task { await store.runSmartCareScan() }
                }
                .appleGlassButton(prominent: true)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Summary Card

    private func summaryCard(
        module: NavigationModule,
        headline: String,
        detail: String,
        status: String?,
        statusColor: Color
    ) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                store.selectedModule = module
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SidebarSymbolIcon(systemImage: module.systemImage, tint: module.primaryAccent, size: 28)
                    Spacer()
                    if let status {
                        GlassStatusPill(text: status, color: statusColor)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(module.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(headline)
                        .font(.headline)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    Text("Open")
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.accentColor)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .appleGlassSurface(cornerRadius: 14, interactive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Computed Display Helpers

    private var healthTint: Color {
        if store.monitor.healthScore >= 80 { return .green }
        if store.monitor.healthScore >= 60 { return .orange }
        return .red
    }

    private var cleanupHeadline: String {
        guard store.cleanupPhase == .completed else { return "Not scanned" }
        let total = store.cleanupTotalBytes + store.purgeTotalBytes
        return total > 0 ? ByteFormat.compact(from: total) : "Clean"
    }

    private var protectionHeadline: String {
        guard store.protectionPhase == .completed else { return "Not scanned" }
        let threats = store.threatFindings.count
        let traces = store.privacyTraces.count
        if threats > 0 { return threats == 1 ? "1 item" : "\(threats) items" }
        if traces > 0 { return traces == 1 ? "1 trace" : "\(traces) traces" }
        return "Protected"
    }

    private var appsDetail: String {
        if store.appsPhase != .completed { return "Uninstaller, leftovers, and updates" }
        let leftovers = store.appLeftovers.count
        return leftovers > 0 ? "\(leftovers) orphaned \(leftovers == 1 ? "leftover" : "leftovers")" : "No orphaned leftovers"
    }

    private var clutterDetail: String {
        if store.clutterPhase != .completed { return "Large files, duplicates, and downloads" }
        let dups = store.duplicateGroups.count
        return "\(store.largeFiles.count) large · \(dups) duplicate \(dups == 1 ? "group" : "groups")"
    }
}
