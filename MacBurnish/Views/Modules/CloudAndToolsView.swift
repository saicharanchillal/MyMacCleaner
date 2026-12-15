import SwiftUI
#if os(macOS)
import AppKit
#endif

// MARK: - Cloud Cleanup

struct CloudCleanupView: View {
    @Bindable var store: MacBurnishStore

    var body: some View {
        VStack(spacing: 0) {
            if case .scanning(let progress, let status) = store.cloudPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.cloudProviders.isEmpty {
                NativeEmptyStateView(
                    systemImage: "icloud",
                    title: "No Cloud Storage Synced",
                    message: "Local folders for iCloud Drive, Google Drive, OneDrive, and Dropbox will appear here when present.",
                    buttonTitle: "Scan Cloud Folders",
                    action: { Task { await store.scanCloud() } }
                )
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(store.cloudProviders) { provider in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 12) {
                                    SidebarSymbolIcon(
                                        systemImage: provider.systemImage,
                                        tint: provider.accentColors.first ?? .blue,
                                        size: 32
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(provider.name)
                                            .font(.headline)
                                        Text("\(provider.fileCount) files · \(ByteFormat.string(from: provider.totalBytes))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    Spacer()
                                    Button("Show in Finder") {
                                        MacActions.revealInFinder(provider.rootURL)
                                    }
                                    .appleGlassButton(prominent: false)
                                    .controlSize(.small)
                                }

                                if !provider.largeFiles.isEmpty {
                                    Divider()
                                    ForEach(provider.largeFiles.prefix(8)) { file in
                                        HStack {
                                            Image(systemName: "doc")
                                                .foregroundStyle(.secondary)
                                            Text(file.name)
                                                .font(.callout)
                                                .lineLimit(1)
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
                                    }
                                }
                            }
                            .appleSurfaceCard(padding: 16)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .task {
            if store.cloudPhase == .idle {
                await store.scanCloud()
            }
        }
    }
}

// MARK: - Tools

struct MyToolsView: View {
    @Bindable var store: MacBurnishStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Quick Utilities")
                    .font(.headline)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) {
                    toolCard(
                        icon: "lock.display",
                        tint: .blue,
                        title: "Clean Display Mode",
                        description: "Dims the screen so you can safely wipe your display and keyboard.",
                        buttonTitle: "Lock Screen"
                    ) {
                        withAnimation(.smooth) {
                            store.isKeyboardLockActive = true
                        }
                    }

                    toolCard(
                        icon: "externaldrive",
                        tint: .teal,
                        title: "Disk Utility",
                        description: "Verify disks, manage APFS volumes, and inspect First Aid.",
                        buttonTitle: "Open"
                    ) {
                        MacActions.openApp(at: "/System/Applications/Utilities/Disk Utility.app")
                    }

                    toolCard(
                        icon: "waveform.path.ecg",
                        tint: .indigo,
                        title: "Activity Monitor",
                        description: "Inspect running processes, CPU threads, energy, and memory.",
                        buttonTitle: "Open"
                    ) {
                        MacActions.openApp(at: "/System/Applications/Utilities/Activity Monitor.app")
                    }

                    toolCard(
                        icon: "internaldrive",
                        tint: .gray,
                        title: "macOS Storage Settings",
                        description: "Manage system recommendations, iCloud Photos, and Documents.",
                        buttonTitle: "Open"
                    ) {
                        MacActions.openURL("x-apple.systempreferences:com.apple.settings.Storage")
                    }

                    toolCard(
                        icon: "eye.slash",
                        tint: .orange,
                        title: "Ignore List",
                        description: "Protect specific files, projects, or caches from every scan.",
                        buttonTitle: "Manage"
                    ) {
                        withAnimation(.snappy) {
                            store.selectedModule = .settings
                        }
                    }
                }

                // Command-Line Companion
                VStack(alignment: .leading, spacing: 10) {
                    Text("Terminal Companion")
                        .font(.headline)
                    HStack(spacing: 12) {
                        SidebarSymbolIcon(systemImage: "terminal", tint: .secondary, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.cliInstalledPath != nil ? "CLI Installed" : "Optional CLI Tool")
                                .font(.callout.weight(.semibold))
                            Text(store.cliInstalledPath ?? "No MacBurnish command-line binary detected in PATH.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Refresh") {
                            store.refreshCLIStatus()
                            store.showToast(store.cliInstalledPath != nil ? "CLI detected" : "CLI not found")
                        }
                        .appleGlassButton(prominent: false)
                        .controlSize(.small)
                    }
                    .appleSurfaceCard(padding: 14)
                }
            }
            .padding(20)
        }
    }

    private func toolCard(
        icon: String,
        tint: Color,
        title: String,
        description: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SidebarSymbolIcon(systemImage: icon, tint: tint, size: 28)
                Spacer()
                Button(buttonTitle, action: action)
                    .appleGlassButton(prominent: false)
                    .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(description).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .appleSurfaceCard(padding: 14)
    }
}

// MARK: - Settings (Native macOS Grouped Form)

struct MacBurnishSettingsView: View {
    @Bindable var store: MacBurnishStore
    @State private var newIgnorePath = ""
    @State private var newPurgeRoot = ""
    @State private var hasFullDiskAccess = MacActions.checkFullDiskAccess()

    var body: some View {
        Form {
            Section("Removal & Safety") {
                Toggle("Move removed files to Trash by default", isOn: $store.settings.moveToTrashByDefault)
                HStack {
                    Text("Large file threshold")
                    Spacer()
                    Stepper("\(store.settings.largeFileThresholdMB) MB", value: $store.settings.largeFileThresholdMB, in: 25...2000, step: 25)
                        .monospacedDigit()
                }
                HStack {
                    Text("Project artifact age threshold")
                    Spacer()
                    Stepper("\(store.settings.purgeAgeThresholdDays) days", value: $store.settings.purgeAgeThresholdDays, in: 1...180, step: 1)
                        .monospacedDigit()
                }
            }

            Section("Ignore List") {
                if store.settings.ignoredPaths.isEmpty {
                    Text("No paths ignored yet. Items added here will be skipped by all scans.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.settings.ignoredPaths, id: \.self) { path in
                        HStack {
                            Text(path)
                                .font(.callout)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Remove") {
                                store.settings.removeIgnoredPath(path)
                            }
                            .buttonStyle(.link)
                            .foregroundStyle(.red)
                        }
                    }
                }
                HStack {
                    TextField("Path to ignore…", text: $newIgnorePath)
                        .labelsHidden()
                    Button("Choose…") {
                        if let folder = MacActions.chooseFolder(prompt: "Ignore Folder") {
                            store.settings.addIgnoredPath(folder.path)
                        }
                    }
                    Button("Add") {
                        store.settings.addIgnoredPath(newIgnorePath)
                        newIgnorePath = ""
                    }
                    .disabled(newIgnorePath.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            Section("Project Scan Folders") {
                if store.settings.customPurgeRoots.isEmpty {
                    Text("Uses default developer folders (~/Projects, ~/Code, ~/dev, ~/GitHub, ~/Developer, ~/Workspace).")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.settings.customPurgeRoots, id: \.self) { path in
                        HStack {
                            Text(path)
                                .font(.callout)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Remove") {
                                store.settings.removeCustomPurgeRoot(path)
                            }
                            .buttonStyle(.link)
                            .foregroundStyle(.red)
                        }
                    }
                }
                HStack {
                    TextField("Custom projects root…", text: $newPurgeRoot)
                        .labelsHidden()
                    Button("Choose…") {
                        if let folder = MacActions.chooseFolder(prompt: "Add Projects Root") {
                            store.settings.addCustomPurgeRoot(folder.path)
                        }
                    }
                    Button("Add") {
                        store.settings.addCustomPurgeRoot(newPurgeRoot)
                        newPurgeRoot = ""
                    }
                    .disabled(newPurgeRoot.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            Section("About") {
                LabeledContent("Version", value: appVersionText)
                LabeledContent("Total Reclaimed", value: ByteFormat.string(from: store.settings.totalReclaimedAllTime))
                LabeledContent("Full Disk Access") {
                    HStack(spacing: 8) {
                        StatusPill(
                            text: hasFullDiskAccess ? "Granted" : "Limited",
                            color: hasFullDiskAccess ? .green : .orange
                        )
                        Button("Re-check") {
                            hasFullDiskAccess = MacActions.checkFullDiskAccess()
                        }
                        .buttonStyle(.link)
                        .font(.callout)
                    }
                }
                if !hasFullDiskAccess {
                    Text("macOS does not auto-add apps to Full Disk Access. Click + in System Settings or drag MacBurnish.app from Finder into the list (especially when running from Xcode DerivedData).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Button("Open Full Disk Access Settings") {
                        MacActions.openFullDiskAccessSettings()
                    }
                    Button("Reveal App in Finder") {
                        MacActions.revealInFinder(Bundle.main.bundleURL)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            hasFullDiskAccess = MacActions.checkFullDiskAccess()
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            hasFullDiskAccess = MacActions.checkFullDiskAccess()
        }
        #endif
    }

    private var appVersionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "6"
        return "\(short) (\(build))"
    }
}
