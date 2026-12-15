import SwiftUI

struct CleanupView: View {
    @Bindable var store: MacBurnishStore
    @State private var searchText = ""
    @State private var showPurgeTab = false
    @State private var safetyFilter: SafetyFilter = .all

    private enum SafetyFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case safeOnly = "Safe"
        case reviewOnly = "Review & Keep"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top controls bar
            HStack(spacing: 12) {
                Picker("Section", selection: $showPurgeTab) {
                    Text("System & Dev Junk").tag(false)
                    Text("Project Artifacts").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()

                Divider()
                    .frame(height: 18)

                Picker("Safety", selection: $safetyFilter) {
                    ForEach(SafetyFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()

                Spacer(minLength: 8)

                if showPurgeTab {
                    Button {
                        if let folder = MacActions.chooseFolder(prompt: "Scan Projects Folder") {
                            Task { await store.scanPurge(customRoot: folder) }
                        }
                    } label: {
                        Label("Choose Folder…", systemImage: "folder")
                    }
                    .appleGlassButton(prominent: false)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            if showPurgeTab {
                purgeContent
            } else {
                cleanupContent
            }
        }
        .searchable(text: $searchText, prompt: showPurgeTab ? "Filter projects or artifacts" : "Filter caches or paths")
        .task {
            if store.cleanupPhase == .idle {
                await store.scanCleanup()
            }
        }
    }

    // MARK: - Cleanup Categories & Items

    @ViewBuilder
    private var cleanupContent: some View {
        if case .scanning(let progress, let status) = store.cleanupPhase {
            VStack(spacing: 14) {
                ProgressView(value: progress)
                    .frame(maxWidth: 300)
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if case .cleaning(let progress, let status) = store.cleanupPhase {
            VStack(spacing: 14) {
                ProgressView(value: progress)
                    .frame(maxWidth: 300)
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.cleanupCategories.isEmpty {
            NativeEmptyStateView(
                systemImage: "internaldrive",
                title: "Scan for Junk Files",
                message: "Find system caches, logs, coding junk, Xcode DerivedData, npm/pip/Cargo/Go caches, terminal logs, and AI tool caches.",
                buttonTitle: "Scan Now",
                action: { Task { await store.scanCleanup() } }
            )
        } else {
            HSplitView {
                // Category list
                List(selection: Binding(
                    get: { store.selectedCleanupGroup },
                    set: { if let val = $0 { store.selectedCleanupGroup = val } }
                )) {
                    ForEach(CleanupGroupKind.allCases) { kind in
                        let cat = store.cleanupCategories.first { $0.kind == kind }
                        let total = cat?.totalBytes ?? 0
                        let safeCount = cat?.items.filter { SafetyAdvisor.assess(cleanItem: $0).level == .safe }.count ?? 0
                        let warnCount = cat?.items.filter { SafetyAdvisor.assess(cleanItem: $0).level != .safe }.count ?? 0
                        HStack(spacing: 10) {
                            SidebarSymbolIcon(systemImage: kind.systemImage, tint: kind.accentColor, size: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.rawValue)
                                    .font(.callout.weight(.medium))
                                HStack(spacing: 6) {
                                    if safeCount > 0 {
                                        Text("\(safeCount) safe")
                                            .foregroundStyle(.green)
                                    }
                                    if warnCount > 0 {
                                        Text("\(warnCount) review")
                                            .foregroundStyle(.orange)
                                    }
                                    if safeCount == 0 && warnCount == 0 {
                                        Text("0 items")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .font(.caption2)
                            }
                            Spacer()
                            Text(ByteFormat.compact(from: total))
                                .font(.callout.weight(.medium))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                        .padding(.vertical, 3)
                        .tag(kind)
                    }
                }
                .listStyle(.inset)
                .frame(minWidth: 235, idealWidth: 270, maxWidth: 320)

                // Items detail pane
                VStack(spacing: 0) {
                    if let catIndex = store.cleanupCategories.firstIndex(where: { $0.kind == store.selectedCleanupGroup }) {
                        let cat = store.cleanupCategories[catIndex]
                        let safeBytes = cat.items.filter { SafetyAdvisor.assess(cleanItem: $0).level == .safe }.reduce(0) { $0 + $1.sizeBytes }
                        let reviewCount = cat.items.filter { SafetyAdvisor.assess(cleanItem: $0).level == .caution }.count
                        let keepCount = cat.items.filter { SafetyAdvisor.assess(cleanItem: $0).level == .keep }.count

                        let filteredItems = cat.items.filter { item in
                            let matchesSearch = searchText.isEmpty ||
                                item.name.localizedCaseInsensitiveContains(searchText) ||
                                item.detail.localizedCaseInsensitiveContains(searchText) ||
                                item.url.path.localizedCaseInsensitiveContains(searchText)
                            guard matchesSearch else { return false }
                            let level = SafetyAdvisor.assess(cleanItem: item).level
                            switch safetyFilter {
                            case .all: return true
                            case .safeOnly: return level == .safe
                            case .reviewOnly: return level != .safe
                            }
                        }

                        // Category header + safety recommendation banner
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cat.kind.rawValue)
                                        .font(.headline)
                                    Text(cat.kind.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Select Safe Only") {
                                    for i in store.cleanupCategories[catIndex].items.indices {
                                        let assessment = SafetyAdvisor.assess(cleanItem: store.cleanupCategories[catIndex].items[i])
                                        store.cleanupCategories[catIndex].items[i].isSelected = (assessment.level == .safe)
                                    }
                                }
                                .buttonStyle(.link)
                                .font(.callout)
                                Button(cat.allSelected ? "Deselect All" : "Select All") {
                                    let newValue = !cat.allSelected
                                    for i in store.cleanupCategories[catIndex].items.indices {
                                        store.cleanupCategories[catIndex].items[i].isSelected = newValue
                                    }
                                }
                                .buttonStyle(.link)
                                .font(.callout)
                            }

                            if !cat.items.isEmpty {
                                HStack(spacing: 12) {
                                    Label("\(ByteFormat.compact(from: safeBytes)) recommended safe", systemImage: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                    if reviewCount > 0 {
                                        Label("\(reviewCount) review first", systemImage: "exclamationmark.triangle.fill")
                                            .foregroundStyle(.orange)
                                    }
                                    if keepCount > 0 {
                                        Label("\(keepCount) not recommended", systemImage: "hand.raised.fill")
                                            .foregroundStyle(.red)
                                    }
                                    Spacer()
                                }
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .appleGlassSurface(cornerRadius: 10, tint: reviewCount > 0 ? .orange.opacity(0.08) : .green.opacity(0.08))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        if !store.lastCleanFailures.isEmpty {
                            HStack(spacing: 10) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(store.lastCleanFailures.count) \(store.lastCleanFailures.count == 1 ? "item" : "items") skipped due to permissions")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.orange)
                                    Text(store.lastCleanFailures.prefix(2).map { "\($0.name) (\($0.permissionHint))" }.joined(separator: ", "))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button("Review & Fix") {
                                    store.smartCareStep = .review
                                    store.selectedModule = .smartCare
                                }
                                .appleGlassButton(prominent: false)
                                .controlSize(.small)
                                if store.lastCleanFailures.contains(where: \.requiresFullDiskAccess) {
                                    Button("Full Disk Access") {
                                        MacActions.openFullDiskAccessSettings()
                                    }
                                    .appleGlassButton(prominent: false)
                                    .controlSize(.small)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .appleGlassSurface(cornerRadius: 10, tint: .orange.opacity(0.10))
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                        }

                        Divider()

                        if filteredItems.isEmpty {
                            NativeEmptyStateView(
                                systemImage: "checkmark.circle",
                                title: "Nothing Found",
                                message: searchText.isEmpty ? "No matching items found in \(cat.kind.rawValue)." : "No items match “\(searchText)”."
                            )
                        } else {
                            List {
                                ForEach(filteredItems) { item in
                                    if let itemIdx = store.cleanupCategories[catIndex].items.firstIndex(where: { $0.id == item.id }) {
                                        let assessment = SafetyAdvisor.assess(cleanItem: item)
                                        HStack(spacing: 10) {
                                            Toggle("", isOn: $store.cleanupCategories[catIndex].items[itemIdx].isSelected)
                                                .toggleStyle(.checkbox)
                                                .labelsHidden()

                                            Image(systemName: assessment.level.systemImage)
                                                .foregroundStyle(assessment.level.color)
                                                .help(assessment.reason)

                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(item.name)
                                                        .font(.callout.weight(.medium))
                                                        .lineLimit(1)
                                                    StatusPill(text: assessment.level.rawValue, color: assessment.level.color)
                                                }
                                                Text(assessment.reason)
                                                    .font(.caption)
                                                    .foregroundStyle(assessment.level == .keep ? .red : .secondary)
                                                    .lineLimit(1)
                                                Text(item.url.path)
                                                    .font(.caption2)
                                                    .foregroundStyle(.tertiary)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                            }

                                            Spacer()

                                            if let modified = item.modifiedDate {
                                                Text(ByteFormat.relativeDate(modified))
                                                    .font(.caption)
                                                    .foregroundStyle(.tertiary)
                                                    .frame(width: 72, alignment: .trailing)
                                            }

                                            Text(ByteFormat.compact(from: item.sizeBytes))
                                                .font(.callout.weight(.medium))
                                                .monospacedDigit()
                                                .frame(width: 78, alignment: .trailing)

                                            Button {
                                                MacActions.revealInFinder(item.url)
                                            } label: {
                                                Image(systemName: "magnifyingglass")
                                            }
                                            .buttonStyle(.borderless)
                                            .help("Reveal in Finder")

                                            Button {
                                                store.settings.addIgnoredPath(item.url.path)
                                                store.cleanupCategories[catIndex].items.removeAll { $0.id == item.id }
                                                store.showToast("Added \(item.name) to Ignore List")
                                            } label: {
                                                Image(systemName: "eye.slash")
                                            }
                                            .buttonStyle(.borderless)
                                            .help("Add to Ignore List")
                                        }
                                        .padding(.vertical, 3)
                                    }
                                }
                            }
                            .listStyle(.inset)
                        }
                    }

                    Divider()

                    // Bottom Action Bar
                    let selectedRisky = store.cleanupCategories.flatMap(\.items).filter {
                        $0.isSelected && SafetyAdvisor.assess(cleanItem: $0).level != .safe
                    }.count

                    HStack {
                        Text("\(store.cleanupSelectedCount) \(store.cleanupSelectedCount == 1 ? "item" : "items") selected")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if selectedRisky > 0 {
                            Label(
                                "\(selectedRisky) \(selectedRisky == 1 ? "requires" : "require") caution",
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                        } else {
                            Text("· \(store.settings.moveToTrashByDefault ? "Moves to Trash" : "Deletes permanently")")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Button {
                            Task { await store.executeCleanup() }
                        } label: {
                            Label("Clean \(ByteFormat.compact(from: store.cleanupSelectedBytes))", systemImage: "trash")
                        }
                        .appleGlassButton(prominent: true)
                        .disabled(store.cleanupSelectedCount == 0)
                    }
                    .floatingGlassBar()
                }
            }
        }
    }

    // MARK: - Project Artifact Purge

    @ViewBuilder
    private var purgeContent: some View {
        VStack(spacing: 0) {
            if case .scanning(let progress, let status) = store.purgePhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.purgeArtifacts.isEmpty {
                NativeEmptyStateView(
                    systemImage: "folder.badge.minus",
                    title: "Scan Project Build Artifacts",
                    message: "Detect regenerable folders like node_modules, .next, .build, DerivedData, target, .venv, Pods, and vendor across your dev projects.",
                    buttonTitle: "Scan Projects",
                    action: { Task { await store.scanPurge() } }
                )
            } else {
                let threshold = store.settings.purgeAgeThresholdDays
                let filtered = store.purgeArtifacts.filter { artifact in
                    let matchesSearch = searchText.isEmpty ||
                        artifact.projectName.localizedCaseInsensitiveContains(searchText) ||
                        artifact.artifactName.localizedCaseInsensitiveContains(searchText) ||
                        artifact.artifactURL.path.localizedCaseInsensitiveContains(searchText)
                    guard matchesSearch else { return false }
                    let level = SafetyAdvisor.assess(purgeArtifact: artifact, thresholdDays: threshold).level
                    switch safetyFilter {
                    case .all: return true
                    case .safeOnly: return level == .safe
                    case .reviewOnly: return level != .safe
                    }
                }
                List {
                    ForEach(filtered) { artifact in
                        if let idx = store.purgeArtifacts.firstIndex(where: { $0.id == artifact.id }) {
                            let assessment = SafetyAdvisor.assess(purgeArtifact: artifact, thresholdDays: threshold)
                            HStack(spacing: 10) {
                                Toggle("", isOn: $store.purgeArtifacts[idx].isSelected)
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()

                                Image(systemName: assessment.level.systemImage)
                                    .foregroundStyle(assessment.level.color)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(artifact.projectName)
                                            .font(.callout.weight(.medium))
                                        StatusPill(text: artifact.artifactName, color: .indigo)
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

                                Text("\(artifact.ageDays)d old")
                                    .font(.caption)
                                    .foregroundStyle(artifact.isRecent ? .orange : .secondary)
                                    .monospacedDigit()

                                Text(ByteFormat.compact(from: artifact.sizeBytes))
                                    .font(.callout.weight(.medium))
                                    .monospacedDigit()
                                    .frame(width: 78, alignment: .trailing)

                                Button {
                                    MacActions.revealInFinder(artifact.artifactURL)
                                } label: {
                                    Image(systemName: "magnifyingglass")
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .listStyle(.inset)

                Divider()

                HStack {
                    Button("Select Safe (≥\(store.settings.purgeAgeThresholdDays)d)") {
                        let days = store.settings.purgeAgeThresholdDays
                        for i in store.purgeArtifacts.indices {
                            store.purgeArtifacts[i].isSelected = store.purgeArtifacts[i].ageDays >= days
                        }
                    }
                    .buttonStyle(.link)
                    Spacer()
                    Button {
                        Task { await store.executePurge() }
                    } label: {
                        Label("Purge \(ByteFormat.compact(from: store.purgeSelectedBytes))", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .disabled(store.purgeSelectedBytes == 0)
                }
                .floatingGlassBar()
            }
        }
        .task {
            if store.purgePhase == .idle {
                await store.scanPurge()
            }
        }
    }
}
