import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ApplicationsView: View {
    @Bindable var store: MacBurnishStore
    @State private var activeTab = 0
    @State private var searchText = ""
    @State private var selectedAppID: String?
    @State private var appPendingUninstall: InstalledApp?
    @State private var appPendingReset: InstalledApp?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("View", selection: $activeTab) {
                    Text("Uninstaller (\(store.installedApps.count))").tag(0)
                    Text("Leftovers (\(store.appLeftovers.count))").tag(1)
                    Text("Updates (\(store.homebrewUpdates.count))").tag(2)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            if case .scanning(let progress, let status) = store.appsPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch activeTab {
                case 0: uninstallerView
                case 1: leftoversView
                default: updatesView
                }
            }
        }
        .searchable(text: $searchText, prompt: activeTab == 0 ? "Search apps or bundle IDs" : "Filter items")
        .task {
            if store.appsPhase == .idle {
                await store.scanApplications()
            } else {
                store.pruneMissingInstalledApps()
            }
            if selectedAppID == nil || !store.installedApps.contains(where: { $0.id == selectedAppID }) {
                selectedAppID = store.installedApps.first?.id
            }
        }
        .confirmationDialog(
            "Uninstall \(appPendingUninstall?.name ?? "App") Completely?",
            isPresented: Binding(
                get: { appPendingUninstall != nil },
                set: { if !$0 { appPendingUninstall = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let app = appPendingUninstall {
                Button("Uninstall App & \(app.selectedAssociatedCount) \(app.selectedAssociatedCount == 1 ? "File" : "Files")", role: .destructive) {
                    Task {
                        await store.uninstallApp(app)
                        selectedAppID = store.installedApps.first?.id
                    }
                    appPendingUninstall = nil
                }
            }
            Button("Cancel", role: .cancel) {
                appPendingUninstall = nil
            }
        } message: {
            if let app = appPendingUninstall {
                let adminNote = app.requiresAdminForAnySelected
                    ? "\n\nSome selected system-level files or receipts will prompt for administrator authentication."
                    : ""
                let runningNote = app.isRunning
                    ? "\n\n\(app.name) is currently running and will be quit first."
                    : ""
                Text("This will remove \(app.name) and \(app.selectedAssociatedCount) selected supporting \(app.selectedAssociatedCount == 1 ? "file" : "files") (\(ByteFormat.string(from: app.totalSizeBytes)) total).\(runningNote)\(adminNote)")
            }
        }
        .confirmationDialog(
            "Reset \(appPendingReset?.name ?? "App")?",
            isPresented: Binding(
                get: { appPendingReset != nil },
                set: { if !$0 { appPendingReset = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let app = appPendingReset {
                Button("Reset App Data (\(app.selectedAssociatedCount) \(app.selectedAssociatedCount == 1 ? "File" : "Files"))", role: .destructive) {
                    Task { await store.resetApp(app) }
                    appPendingReset = nil
                }
            }
            Button("Cancel", role: .cancel) {
                appPendingReset = nil
            }
        } message: {
            if let app = appPendingReset {
                Text("Keeps \(app.name).app installed and removes \(app.selectedAssociatedCount) selected cache, preference, and support \(app.selectedAssociatedCount == 1 ? "item" : "items") (\(ByteFormat.string(from: app.selectedAssociatedBytes))).")
            }
        }
    }

    // MARK: - Complete Uninstaller (Master-Detail)

    private var filteredApps: [InstalledApp] {
        store.installedApps.filter {
            searchText.isEmpty ||
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            ($0.bundleIdentifier?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    private var uninstallerView: some View {
        HSplitView {
            List(selection: $selectedAppID) {
                ForEach(filteredApps) { app in
                    let assessment = SafetyAdvisor.assess(app: app)
                    HStack(spacing: 10) {
                        appIcon(for: app.url, size: 30)

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(app.name)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                if app.isRunning {
                                    Circle()
                                        .fill(.green)
                                        .frame(width: 6, height: 6)
                                        .help("Currently running")
                                }
                                if assessment.level == .keep {
                                    Image(systemName: "hand.raised.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                        .help(assessment.reason)
                                } else if assessment.level == .caution {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                        .help(assessment.reason)
                                }
                            }
                            Text("\(app.architecture) · \(app.associatedFiles.count) linked")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(ByteFormat.compact(from: app.totalSizeBytes))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 3)
                    .tag(app.id)
                }
            }
            .listStyle(.inset)
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 360)

            // Detail inspector showing EVERY file associated with the selected app
            if let appIndex = store.installedApps.firstIndex(where: { $0.id == selectedAppID }) {
                let app = store.installedApps[appIndex]
                VStack(spacing: 0) {
                    // App identity header
                    HStack(alignment: .center, spacing: 14) {
                        appIcon(for: app.url, size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(app.name)
                                    .font(.title2.weight(.semibold))
                                if app.isRunning {
                                    StatusPill(text: "Running", color: .green)
                                }
                            }
                            Text("\(app.bundleIdentifier ?? "No bundle identifier") · v\(app.version) · \(app.architecture)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(app.url.path)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button {
                            MacActions.revealInFinder(app.url)
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .appleGlassButton(prominent: false)
                        .help("Reveal in Finder")
                    }
                    .padding(18)

                    let appAssessment = SafetyAdvisor.assess(app: app)
                    HStack(spacing: 8) {
                        Image(systemName: appAssessment.level.systemImage)
                            .foregroundStyle(appAssessment.level.color)
                        Text(appAssessment.level.label + ":")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appAssessment.level.color)
                        Text(appAssessment.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .appleGlassSurface(cornerRadius: 10, tint: appAssessment.level.color.opacity(0.12))
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)

                    Divider()

                    // Associated files list grouped by selection state
                    HStack {
                        Text("Associated Files (\(app.associatedFiles.count))")
                            .font(.headline)
                        Text("· \(ByteFormat.compact(from: app.leftoversSizeBytes))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Spacer()
                        if !app.associatedFiles.isEmpty {
                            let allSel = app.associatedFiles.allSatisfy(\.isSelected)
                            Button(allSel ? "Deselect All" : "Select All") {
                                for i in store.installedApps[appIndex].associatedFiles.indices {
                                    store.installedApps[appIndex].associatedFiles[i].isSelected = !allSel
                                }
                            }
                            .buttonStyle(.link)
                            .font(.callout)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)

                    List {
                        // App Bundle itself (always included on Uninstall)
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.square.fill")
                                .foregroundStyle(Color.accentColor)
                            Image(systemName: "app.badge")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(app.name).app")
                                    .font(.callout.weight(.medium))
                                Text("Application Bundle · \(app.url.path)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(ByteFormat.compact(from: app.appSizeBytes))
                                .font(.callout.weight(.medium))
                                .monospacedDigit()
                        }
                        .padding(.vertical, 3)

                        if app.associatedFiles.isEmpty {
                            Text("No additional supporting files detected in user or system Library folders.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(app.associatedFiles) { file in
                                if let fIdx = store.installedApps[appIndex].associatedFiles.firstIndex(where: { $0.id == file.id }) {
                                    let fAssessment = SafetyAdvisor.assess(associatedFile: file)
                                    HStack(spacing: 10) {
                                        Toggle("", isOn: $store.installedApps[appIndex].associatedFiles[fIdx].isSelected)
                                            .toggleStyle(.checkbox)
                                            .labelsHidden()
                                        Image(systemName: fAssessment.level.systemImage)
                                            .foregroundStyle(fAssessment.level.color)
                                            .frame(width: 18)
                                            .help(fAssessment.reason)
                                        VStack(alignment: .leading, spacing: 1) {
                                            HStack(spacing: 6) {
                                                Text(file.url.lastPathComponent)
                                                    .font(.callout)
                                                    .lineLimit(1)
                                                StatusPill(text: file.kindLabel, color: file.requiresAdmin ? .orange : .secondary)
                                                StatusPill(text: fAssessment.level.rawValue, color: fAssessment.level.color)
                                            }
                                            Text("\(fAssessment.reason) · \(file.url.path)")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        Text(ByteFormat.compact(from: file.sizeBytes))
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                        Button {
                                            MacActions.revealInFinder(file.url)
                                        } label: {
                                            Image(systemName: "magnifyingglass")
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    }
                    .listStyle(.inset)

                    Divider()

                    // Action bar
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Total removal: \(ByteFormat.string(from: app.totalSizeBytes))")
                                .font(.callout.weight(.medium))
                                .monospacedDigit()
                            Text("App + \(app.selectedAssociatedCount) of \(app.associatedFiles.count) associated \(app.associatedFiles.count == 1 ? "file" : "files")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        AppleGlassGroup(spacing: 8) {
                            HStack(spacing: 8) {
                                Button("Reset App") {
                                    appPendingReset = app
                                }
                                .appleGlassButton(prominent: false)
                                .disabled(app.selectedAssociatedCount == 0)

                                Button(role: .destructive) {
                                    appPendingUninstall = app
                                } label: {
                                    Label("Uninstall Completely", systemImage: "trash")
                                }
                                .appleGlassButton(prominent: true)
                                .tint(.red)
                            }
                        }
                    }
                    .floatingGlassBar()
                }
            } else {
                NativeEmptyStateView(
                    systemImage: "square.grid.2x2",
                    title: "Select an Application",
                    message: "Choose an app on the left to inspect every associated cache, preference, container, launch agent, receipt, and supporting file."
                )
            }
        }
    }

    // MARK: - Orphaned Leftovers

    private var leftoversView: some View {
        let filtered = store.appLeftovers.filter {
            searchText.isEmpty ||
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.sourceLabel.localizedCaseInsensitiveContains(searchText)
        }
        return VStack(spacing: 0) {
            if filtered.isEmpty {
                NativeEmptyStateView(
                    systemImage: "checkmark.circle",
                    title: "No Orphaned Leftovers",
                    message: "Remaining files from previously deleted apps will appear here."
                )
            } else {
                List {
                    ForEach(filtered) { item in
                        if let idx = store.appLeftovers.firstIndex(where: { $0.id == item.id }) {
                            HStack(spacing: 10) {
                                Toggle("", isOn: $store.appLeftovers[idx].isSelected)
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.name)
                                            .font(.callout.weight(.medium))
                                        StatusPill(text: item.sourceLabel, color: .secondary)
                                    }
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
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .listStyle(.inset)

                Divider()

                let selectedBytes = store.appLeftovers.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
                let leftoverSel = store.appLeftovers.filter(\.isSelected).count
                HStack {
                    Text("\(leftoverSel) \(leftoverSel == 1 ? "leftover" : "leftovers") selected")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        Task { await store.removeSelectedLeftovers() }
                    } label: {
                        Label("Remove \(ByteFormat.compact(from: selectedBytes))", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .disabled(selectedBytes == 0)
                }
                .floatingGlassBar()
            }
        }
    }

    // MARK: - Homebrew Updates

    private var updatesView: some View {
        VStack(spacing: 0) {
            if !store.homebrewInstalled {
                NativeEmptyStateView(
                    systemImage: "shippingbox",
                    title: "Homebrew Not Detected",
                    message: "Install Homebrew to check outdated formulae and desktop casks from this panel."
                )
            } else if store.homebrewUpdates.isEmpty {
                NativeEmptyStateView(
                    systemImage: "checkmark.circle",
                    title: "All Packages Up to Date",
                    message: "No outdated Homebrew formulae or casks were found."
                )
            } else {
                List(store.homebrewUpdates) { pkg in
                    HStack(spacing: 12) {
                        Image(systemName: pkg.isCask ? "macwindow" : "terminal")
                            .foregroundStyle(.blue)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pkg.name)
                                .font(.callout.weight(.medium))
                            Text(pkg.isCask ? "Cask application" : "Formula package")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(pkg.installedVersion) → \(pkg.currentVersion)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Button("Update") {
                            let cmd = pkg.isCask ? "brew upgrade --cask \(pkg.name)" : "brew upgrade \(pkg.name)"
                            MacActions.openTerminal(with: cmd)
                        }
                        .appleGlassButton(prominent: false)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)

                Divider()

                HStack {
                    Text("\(store.homebrewUpdates.count) outdated \(store.homebrewUpdates.count == 1 ? "package" : "packages")")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        MacActions.openTerminal(with: "brew upgrade")
                    } label: {
                        Label("Upgrade All in Terminal", systemImage: "terminal")
                    }
                    .appleGlassButton(prominent: true)
                }
                .floatingGlassBar()
            }
        }
    }

    @ViewBuilder
    private func appIcon(for url: URL, size: CGFloat) -> some View {
        #if os(macOS)
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
        #else
        Image(systemName: "app.fill")
            .frame(width: size, height: size)
        #endif
    }
}
