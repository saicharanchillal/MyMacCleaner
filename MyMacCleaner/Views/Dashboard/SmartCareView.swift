import SwiftUI

struct SmartCareView: View {
    @Bindable var store: PureMacStore

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 12)
    ]

    var body: some View {
        ZStack {
            switch store.smartCareStep {
            case .overview:
                overviewContent
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            case .cleaning:
                cleaningStageContent
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            case .review:
                reviewStageContent
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .done:
                doneStageContent
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .animation(.snappy(duration: 0.30), value: store.smartCareStep)
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
    }

    // MARK: - Bottom Bar

    @ViewBuilder
    private var bottomBar: some View {
        if store.smartCareStep == .review {
            let selectedReview = store.smartCareReviewItems.filter(\.isSelected)
            let selectedPurge = store.purgeArtifacts.filter(\.isSelected)
            let totalApprovedCount = selectedReview.count + selectedPurge.count
            let selectedBytes = selectedReview.reduce(0) { $0 + $1.sizeBytes } + selectedPurge.reduce(0) { $0 + $1.sizeBytes }
            HStack(spacing: 12) {
                Button {
                    withAnimation(.snappy(duration: 0.28)) {
                        store.smartCareStep = .overview
                    }
                } label: {
                    Label("Back to Overview", systemImage: "chevron.left")
                }
                .appleGlassButton(prominent: false)

                Spacer()

                if totalApprovedCount > 0 {
                    Text("\(totalApprovedCount) \(totalApprovedCount == 1 ? "item" : "items") approved")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if totalApprovedCount > 0 {
                    Button {
                        Task {
                            await store.executeSmartCareApproved(cleanItems: selectedReview, purgeItems: selectedPurge)
                        }
                    } label: {
                        Label("Clean Approved (\(ByteFormat.compact(from: selectedBytes)))", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                } else {
                    Button("Done") {
                        withAnimation(.snappy(duration: 0.28)) {
                            store.smartCareStep = .overview
                        }
                    }
                    .appleGlassButton(prominent: true)
                }
            }
            .floatingGlassBar()
        } else if store.settings.totalReclaimedAllTime > 0 && store.smartCareStep != .cleaning {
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

    // MARK: - Stage 1: Overview

    private var overviewContent: some View {
        ScrollView {
            VStack(spacing: 28) {
                heroSection

                AppleGlassGroup(spacing: 12) {
                    LazyVGrid(columns: columns, spacing: 12) {
                        summaryCard(
                            module: .cleanup,
                            headline: cleanupHeadline,
                            detail: cleanupDetail,
                            status: cleanupStatus,
                            statusColor: store.lastCleanFailures.isEmpty ? .teal : .orange
                        )
                        summaryCard(
                            module: .protection,
                            headline: protectionHeadline,
                            detail: "Launch agents, daemons, and privacy traces",
                            status: store.threatFindings.isEmpty ? (store.protectionPhase.hasResults ? "Clear" : nil) : "Review",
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
                            headline: store.appsPhase.hasResults ? "\(store.installedApps.count) Apps" : "Not scanned",
                            detail: appsDetail,
                            status: store.homebrewUpdates.isEmpty ? nil : "\(store.homebrewUpdates.count) updates",
                            statusColor: .blue
                        )
                        summaryCard(
                            module: .myClutter,
                            headline: store.clutterPhase.hasResults ? ByteFormat.compact(from: store.clutterTotalBytes) : "Not scanned",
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
    }

    // MARK: - Stage 2: Live Cleaning Animation

    private var cleaningStageContent: some View {
        let p = store.smartCareCleanProgress ?? SmartCareCleanProgress()
        return VStack(spacing: 22) {
            Spacer(minLength: 20)

            PrecisionRingGauge(
                progress: max(0.05, p.fraction),
                lineWidth: 11,
                tint: .blue,
                size: 158
            ) {
                AnyView(
                    VStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(.blue)
                            .symbolEffect(.pulse, isActive: true)
                        Text(ByteFormat.compact(from: p.cleanedBytes))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("Cleaned")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                )
            }
            .padding(14)
            .appleGlassCircle()

            VStack(spacing: 6) {
                Text("Cleaning Your Mac…")
                    .font(.largeTitle.weight(.semibold))
                Text("\(p.processedCount) of \(max(1, p.totalCount)) processed · \(p.cleanedCount) cleaned\(p.skippedCount > 0 ? " · \(p.skippedCount) skipped" : "")")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            ProgressView(value: p.fraction)
                .frame(maxWidth: 380)

            // Active item card
            if !p.currentItemName.isEmpty {
                HStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.small)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.currentItemName)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Text(p.currentItemPath)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Text(ByteFormat.compact(from: p.currentItemSizeBytes))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: 540)
                .appleGlassSurface(cornerRadius: 14, tint: .blue.opacity(0.08))
            }

            // Rolling checklist of recently cleaned items
            if !p.recentlyCleaned.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(p.recentlyCleaned.prefix(5), id: \.self) { name in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                            Text(name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: 540)
                .animation(.snappy(duration: 0.22), value: p.recentlyCleaned)
            }

            Spacer(minLength: 20)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Stage 3: Review & Permissions Transition

    private var reviewStageContent: some View {
        let failures = store.lastCleanFailures
        let reviewItems = store.smartCareReviewItems
        let needsFDA = failures.contains(where: \.requiresFullDiskAccess)

        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header transition banner
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill((failures.isEmpty ? Color.orange : Color.red).opacity(0.14))
                            .frame(width: 48, height: 48)
                        Image(systemName: failures.isEmpty ? "exclamationmark.triangle.fill" : "lock.shield.fill")
                            .font(.title3)
                            .foregroundStyle(failures.isEmpty ? .orange : .red)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(failures.isEmpty ? "Review Remaining Items" : "Action Needed: Review & Permissions")
                            .font(.title2.weight(.semibold))
                        if let summary = store.lastCleanedSummary {
                            Text("Cleaned \(ByteFormat.compact(from: summary.bytes)) across \(summary.count) \(summary.count == 1 ? "item" : "items"). Approve, grant permission, or exclude the items below.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("These items require your review or macOS permission before MyMacCleaner removes them.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .padding(16)
                .appleGlassSurface(cornerRadius: 16, tint: (failures.isEmpty ? Color.orange : Color.red).opacity(0.08))

                // Section A: Skipped due to permissions / errors
                if !failures.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Skipped Due to Permissions (\(failures.count))", systemImage: "lock.fill")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Spacer()
                            if needsFDA {
                                Button {
                                    MacActions.revealInFinder(Bundle.main.bundleURL)
                                } label: {
                                    Label("Reveal App", systemImage: "folder")
                                }
                                .appleGlassButton(prominent: false)
                                .controlSize(.small)
                                .help("Drag MyMacCleaner.app into Full Disk Access if it isn't listed")

                                Button {
                                    MacActions.openFullDiskAccessSettings()
                                } label: {
                                    Label("Open Full Disk Access", systemImage: "gearshape")
                                }
                                .appleGlassButton(prominent: false)
                                .controlSize(.small)
                            }
                        }

                        VStack(spacing: 8) {
                            ForEach(failures) { failure in
                                failureRow(failure)
                            }
                        }
                    }
                }

                // Section B: Items needing review / keep caution
                if !reviewItems.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Needs Your Review (\(reviewItems.count))", systemImage: "exclamationmark.triangle.fill")
                                .font(.headline)
                            Spacer()
                            Button("Exclude Unchecked") {
                                let unchecked = reviewItems.filter { !$0.isSelected }
                                for item in unchecked {
                                    store.excludeCleanPath(item.url.path, displayName: item.name)
                                }
                            }
                            .buttonStyle(.link)
                            .font(.callout)
                        }

                        VStack(spacing: 8) {
                            ForEach(reviewItems) { item in
                                reviewItemRow(item)
                            }
                        }
                    }
                }

                // Section C: Project build artifacts (node_modules, .build, DerivedData, etc.)
                if !store.purgeArtifacts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Project Build Artifacts (\(store.purgeArtifacts.count))", systemImage: "hammer.fill")
                                .font(.headline)
                            Spacer()
                            Button("Select Stale") {
                                for a in store.purgeArtifacts {
                                    store.setPurgeArtifactSelection(id: a.id, isSelected: a.ageDays >= store.settings.purgeAgeThresholdDays)
                                }
                            }
                            .buttonStyle(.link)
                            .font(.callout)
                        }

                        VStack(spacing: 8) {
                            ForEach(store.purgeArtifacts) { artifact in
                                purgeArtifactReviewRow(artifact)
                            }
                        }
                    }
                }

                if failures.isEmpty && reviewItems.isEmpty && store.purgeArtifacts.isEmpty {
                    NativeEmptyStateView(
                        systemImage: "checkmark.circle.fill",
                        title: "All Caught Up",
                        message: "No remaining items require review or permissions.",
                        buttonTitle: "Back to Overview",
                        action: {
                            withAnimation(.snappy(duration: 0.28)) {
                                store.smartCareStep = .overview
                            }
                        }
                    )
                }
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
    }

    private func failureRow(_ failure: CleanFailureItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: failure.requiresFullDiskAccess ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(failure.name)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                        GlassStatusPill(text: failure.permissionHint, color: .orange, systemImage: "lock.fill")
                    }
                    Text(failure.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(failure.url.path)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Text(ByteFormat.compact(from: failure.sizeBytes))
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
            }

            HStack(spacing: 8) {
                Spacer()
                Button {
                    MacActions.revealInFinder(failure.url)
                } label: {
                    Label("Reveal", systemImage: "magnifyingglass")
                }
                .appleGlassButton(prominent: false)
                .controlSize(.small)

                Button {
                    store.excludeCleanPath(failure.url.path, displayName: failure.name)
                } label: {
                    Label("Exclude", systemImage: "eye.slash")
                }
                .appleGlassButton(prominent: false)
                .controlSize(.small)

                if failure.requiresFullDiskAccess {
                    Button {
                        MacActions.openFullDiskAccessSettings()
                    } label: {
                        Label("Grant Access", systemImage: "lock.open")
                    }
                    .appleGlassButton(prominent: false)
                    .controlSize(.small)
                }

                Button {
                    Task {
                        await store.retryCleanFailure(failure, withAdmin: failure.requiresAdmin)
                    }
                } label: {
                    Label(failure.requiresAdmin ? "Retry with Admin" : "Retry", systemImage: "arrow.clockwise")
                }
                .appleGlassButton(prominent: true)
                .controlSize(.small)
            }
        }
        .padding(14)
        .appleGlassSurface(cornerRadius: 12, tint: .orange.opacity(0.08))
    }

    private func reviewItemRow(_ item: CleanItem) -> some View {
        let assessment = SafetyAdvisor.assess(cleanItem: item)
        return HStack(spacing: 12) {
            Toggle(
                "",
                isOn: Binding(
                    get: { item.isSelected },
                    set: { store.setCleanItemSelection(id: item.id, isSelected: $0) }
                )
            )
            .toggleStyle(.checkbox)
            .labelsHidden()

            Image(systemName: assessment.level.systemImage)
                .foregroundStyle(assessment.level.color)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    StatusPill(text: item.group.rawValue, color: .secondary)
                    StatusPill(text: assessment.level.rawValue, color: assessment.level.color)
                }
                Text(assessment.reason)
                    .font(.caption)
                    .foregroundStyle(assessment.level == .keep ? .red : .secondary)
                    .lineLimit(2)
                Text(item.url.path)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(ByteFormat.compact(from: item.sizeBytes))
                .font(.callout.weight(.medium))
                .monospacedDigit()

            Button {
                MacActions.revealInFinder(item.url)
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Reveal in Finder")

            Button {
                store.excludeCleanPath(item.url.path, displayName: item.name)
            } label: {
                Image(systemName: "eye.slash")
            }
            .buttonStyle(.borderless)
            .help("Exclude permanently (add to Ignore List)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .appleGlassSurface(cornerRadius: 12)
    }

    private func purgeArtifactReviewRow(_ artifact: PurgeArtifact) -> some View {
        let assessment = SafetyAdvisor.assess(purgeArtifact: artifact, thresholdDays: store.settings.purgeAgeThresholdDays)
        return HStack(spacing: 12) {
            Toggle(
                "",
                isOn: Binding(
                    get: { artifact.isSelected },
                    set: { store.setPurgeArtifactSelection(id: artifact.id, isSelected: $0) }
                )
            )
            .toggleStyle(.checkbox)
            .labelsHidden()

            Image(systemName: assessment.level.systemImage)
                .foregroundStyle(assessment.level.color)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(artifact.projectName) / \(artifact.artifactName)")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    StatusPill(text: "\(artifact.ageDays)d old", color: .secondary)
                    StatusPill(text: assessment.level.rawValue, color: assessment.level.color)
                }
                Text(assessment.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(artifact.artifactURL.path)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(ByteFormat.compact(from: artifact.sizeBytes))
                .font(.callout.weight(.medium))
                .monospacedDigit()

            Button {
                MacActions.revealInFinder(artifact.artifactURL)
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Reveal in Finder")

            Button {
                store.excludeCleanPath(artifact.artifactURL.path, displayName: "\(artifact.projectName)/\(artifact.artifactName)")
            } label: {
                Image(systemName: "eye.slash")
            }
            .buttonStyle(.borderless)
            .help("Exclude permanently (add to Ignore List)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .appleGlassSurface(cornerRadius: 12)
    }

    // MARK: - Stage 4: Done Summary

    private var doneStageContent: some View {
        let summary = store.lastCleanedSummary ?? (0, 0, 0)
        return VStack(spacing: 20) {
            Spacer()
            PrecisionRingGauge(
                progress: 1.0,
                lineWidth: 11,
                tint: .green,
                size: 148
            ) {
                AnyView(
                    VStack(spacing: 2) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(.green)
                            .symbolEffect(.bounce, value: store.smartCareStep)
                    }
                )
            }
            .padding(14)
            .appleGlassCircle()

            VStack(spacing: 6) {
                Text("Cleanup Complete")
                    .font(.largeTitle.weight(.semibold))
                Text("Freed \(ByteFormat.string(from: summary.bytes)) across \(summary.count) \(summary.count == 1 ? "item" : "items").")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            AppleGlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Back to Overview") {
                        withAnimation(.snappy(duration: 0.28)) {
                            store.smartCareStep = .overview
                        }
                    }
                    .appleGlassButton(prominent: true)
                    .controlSize(.large)

                    Button {
                        Task { await store.runSmartCareScan() }
                    } label: {
                        Label("Scan Again", systemImage: "arrow.clockwise")
                    }
                    .appleGlassButton(prominent: false)
                    .controlSize(.large)
                }
            }
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Hero Section (Overview)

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
                let safeSelectedBytes = store.smartCareSelectedSafeBytes
                let reviewCount = store.smartCareReviewItems.count + store.purgeArtifacts.count
                let failedCount = store.lastCleanFailures.count

                PrecisionRingGauge(
                    progress: reclaimable > 0 ? 0.85 : 1.0,
                    lineWidth: 10,
                    tint: failedCount > 0 ? .orange : (reclaimable > 0 ? .blue : .green),
                    size: 136
                ) {
                    AnyView(
                        VStack(spacing: 2) {
                            if reclaimable > 0 || failedCount > 0 {
                                Text(ByteFormat.compact(from: max(reclaimable, store.cleanupTotalBytes)))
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
                    Text(reclaimable > 0 || failedCount > 0 ? "Review Complete" : "Your Mac is in Great Shape")
                        .font(.largeTitle.weight(.semibold))
                    Text(reclaimable > 0 || failedCount > 0
                         ? "Clean safe items first, then review cautious or permission-blocked items."
                         : "No urgent cleanup or security issues were detected.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    if safeSelectedBytes > 0 || reviewCount > 0 || failedCount > 0 {
                        AppleGlassGroup(spacing: 8) {
                            HStack(spacing: 8) {
                                if safeSelectedBytes > 0 {
                                    GlassStatusPill(
                                        text: "\(ByteFormat.compact(from: safeSelectedBytes)) safe selected",
                                        color: .green,
                                        systemImage: "checkmark.circle.fill"
                                    )
                                }
                                if reviewCount > 0 {
                                    Button {
                                        withAnimation(.snappy(duration: 0.28)) {
                                            store.smartCareStep = .review
                                        }
                                    } label: {
                                        GlassStatusPill(
                                            text: "\(reviewCount) \(reviewCount == 1 ? "item needs" : "items need") review",
                                            color: .orange,
                                            systemImage: "exclamationmark.triangle.fill"
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                                if failedCount > 0 {
                                    Button {
                                        withAnimation(.snappy(duration: 0.28)) {
                                            store.smartCareStep = .review
                                        }
                                    } label: {
                                        GlassStatusPill(
                                            text: "\(failedCount) skipped (permission)",
                                            color: .red,
                                            systemImage: "lock.fill"
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }

                AppleGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        if safeSelectedBytes > 0 {
                            Button {
                                Task {
                                    await store.executeCleanup(
                                        fromSmartCare: true,
                                        itemsOverride: store.smartCareSelectedSafeItems
                                    )
                                }
                            } label: {
                                Label("Clean \(ByteFormat.compact(from: safeSelectedBytes))", systemImage: "trash")
                            }
                            .appleGlassButton(prominent: true)
                            .controlSize(.large)
                        } else if store.cleanupSelectedBytes > 0 {
                            Button {
                                Task { await store.executeCleanup(fromSmartCare: true) }
                            } label: {
                                Label("Clean \(ByteFormat.compact(from: store.cleanupSelectedBytes))", systemImage: "trash")
                            }
                            .appleGlassButton(prominent: true)
                            .controlSize(.large)
                        }

                        if reviewCount > 0 || failedCount > 0 {
                            Button {
                                withAnimation(.snappy(duration: 0.28)) {
                                    store.smartCareStep = .review
                                }
                            } label: {
                                Label(
                                    "Review \(store.smartCareTotalReviewCount)",
                                    systemImage: failedCount > 0 ? "lock.shield" : "checklist"
                                )
                            }
                            .appleGlassButton(prominent: safeSelectedBytes == 0 && store.cleanupSelectedBytes == 0)
                            .controlSize(.large)
                        }

                        Button {
                            Task { await store.runSmartCareScan() }
                        } label: {
                            Label("Scan Again", systemImage: "arrow.clockwise")
                        }
                        .appleGlassButton(prominent: safeSelectedBytes == 0 && store.cleanupSelectedBytes == 0 && reviewCount == 0 && failedCount == 0)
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
        guard store.cleanupPhase.hasResults else { return "Not scanned" }
        let total = store.cleanupTotalBytes + store.purgeTotalBytes
        return total > 0 ? ByteFormat.compact(from: total) : "Clean"
    }

    private var cleanupDetail: String {
        if !store.lastCleanFailures.isEmpty {
            let n = store.lastCleanFailures.count
            return "\(n) skipped due to permissions — tap Review"
        }
        return "System, coding, terminal, and AI caches"
    }

    private var cleanupStatus: String? {
        guard store.cleanupPhase.hasResults else { return nil }
        if !store.lastCleanFailures.isEmpty { return "Permission" }
        return (store.cleanupTotalBytes + store.purgeTotalBytes) > 0 ? "Ready" : "Clean"
    }

    private var protectionHeadline: String {
        guard store.protectionPhase.hasResults else { return "Not scanned" }
        let threats = store.threatFindings.count
        let traces = store.privacyTraces.count
        if threats > 0 { return threats == 1 ? "1 item" : "\(threats) items" }
        if traces > 0 { return traces == 1 ? "1 trace" : "\(traces) traces" }
        return "Protected"
    }

    private var appsDetail: String {
        if !store.appsPhase.hasResults { return "Uninstaller, leftovers, and updates" }
        let leftovers = store.appLeftovers.count
        return leftovers > 0 ? "\(leftovers) orphaned \(leftovers == 1 ? "leftover" : "leftovers")" : "No orphaned leftovers"
    }

    private var clutterDetail: String {
        if !store.clutterPhase.hasResults { return "Large files, duplicates, and downloads" }
        let dups = store.duplicateGroups.count
        return "\(store.largeFiles.count) large · \(dups) duplicate \(dups == 1 ? "group" : "groups")"
    }
}
