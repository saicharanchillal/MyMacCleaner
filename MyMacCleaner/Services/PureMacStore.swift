import Foundation
import SwiftUI
import Observation

@Observable
final class PureMacStore {
    var settings = AppSettings()
    let monitor = SystemMonitor()

    var selectedModule: NavigationModule = .smartCare
    var toastMessage: String?
    var isKeyboardLockActive: Bool = false

    // Smart Care
    var smartCarePhase: ScanPhase = .idle

    // Cleanup & Project Purge
    var cleanupPhase: ScanPhase = .idle
    var cleanupCategories: [CleanupCategoryResult] = []
    var selectedCleanupGroup: CleanupGroupKind = .devTools
    var purgePhase: ScanPhase = .idle
    var purgeArtifacts: [PurgeArtifact] = []
    var customPurgeScanRoot: URL? = nil

    // Protection
    var protectionPhase: ScanPhase = .idle
    var threatFindings: [ThreatFinding] = []
    var privacyTraces: [PrivacyTraceItem] = []

    // Performance
    var maintenanceTasks: [MaintenanceTaskItem] = [
        MaintenanceTaskItem(
            id: "ram",
            title: "Free Inactive Memory",
            description: "Releases inactive and cached memory pages so active apps stay responsive.",
            systemImage: "memorychip",
            requiresAdmin: true
        ),
        MaintenanceTaskItem(
            id: "dns",
            title: "Flush DNS Cache",
            description: "Clears stale DNS records to resolve slow or broken website lookups.",
            systemImage: "network",
            requiresAdmin: true
        ),
        MaintenanceTaskItem(
            id: "quicklook",
            title: "Reset Quick Look Cache",
            description: "Clears corrupted Finder thumbnail and preview caches.",
            systemImage: "eye",
            requiresAdmin: false
        ),
        MaintenanceTaskItem(
            id: "launchservices",
            title: "Rebuild Launch Services",
            description: "Fixes duplicate entries in the Open With menu and refreshes app associations.",
            systemImage: "arrow.triangle.2.circlepath",
            requiresAdmin: false
        ),
        MaintenanceTaskItem(
            id: "simulators",
            title: "Delete Unavailable Simulators",
            description: "Removes outdated Xcode simulator runtimes and devices that are no longer available.",
            systemImage: "iphone.slash",
            requiresAdmin: false
        ),
        MaintenanceTaskItem(
            id: "purgeable",
            title: "Inspect Purgeable Space",
            description: "Measures macOS reclaimable space and refreshes volume capacity.",
            systemImage: "internaldrive",
            requiresAdmin: false
        ),
        MaintenanceTaskItem(
            id: "timemachine",
            title: "Check Time Machine Snapshots",
            description: "Lists local APFS snapshots stored on your startup disk.",
            systemImage: "clock.arrow.circlepath",
            requiresAdmin: false
        ),
        MaintenanceTaskItem(
            id: "spotlight",
            title: "Spotlight Index Settings",
            description: "Opens Spotlight settings to inspect or rebuild indexing.",
            systemImage: "magnifyingglass",
            requiresAdmin: false
        )
    ]
    var loginItems: [LoginItemEntry] = []
    var loginItemsLoaded: Bool = false

    // Applications
    var appsPhase: ScanPhase = .idle
    var installedApps: [InstalledApp] = []
    var appLeftovers: [AppLeftover] = []
    var homebrewInstalled: Bool = false
    var homebrewUpdates: [HomebrewUpdateItem] = []
    var updatesChecked: Bool = false

    // My Clutter
    var clutterPhase: ScanPhase = .idle
    var largeFiles: [ClutterItem] = []
    var downloadItems: [ClutterItem] = []
    var duplicateGroups: [DuplicateGroup] = []
    var similarImageGroups: [SimilarImageGroup] = []
    var emptyFolders: [EmptyFolderItem] = []
    var customClutterRoot: URL? = nil

    // Apple Photos Duplicate Finder (PhotoKit)
    var photoAuthState: PhotoLibraryAuthState = .notDetermined
    var photoScanPhase: ScanPhase = .idle
    var photoDuplicateGroups: [PhotoDuplicateGroup] = []

    // Space Lens
    var spaceLensPhase: ScanPhase = .idle
    var spaceLensStack: [StorageNode] = []
    var currentSpaceNode: StorageNode? { spaceLensStack.last }

    // Cloud Cleanup
    var cloudPhase: ScanPhase = .idle
    var cloudProviders: [CloudProviderSummary] = []

    // MyMacCleaner CLI Companion
    var cliInstalledPath: String? = nil

    // MARK: - Computed Totals

    var cleanupTotalBytes: Int64 {
        cleanupCategories.reduce(0) { $0 + $1.totalBytes }
    }

    var cleanupSelectedBytes: Int64 {
        cleanupCategories.reduce(0) { $0 + $1.selectedBytes }
    }

    var cleanupSelectedCount: Int {
        cleanupCategories.reduce(0) { $0 + $1.selectedCount }
    }

    var purgeSelectedBytes: Int64 {
        purgeArtifacts.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var purgeTotalBytes: Int64 {
        purgeArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    var clutterTotalBytes: Int64 {
        let large = largeFiles.reduce(0) { $0 + $1.sizeBytes }
        let dl = downloadItems.reduce(0) { $0 + $1.sizeBytes }
        let dup = duplicateGroups.reduce(0) { $0 + $1.items.dropFirst().reduce(0) { $0 + $1.sizeBytes } }
        return large + dl + dup
    }

    var aiClutterItems: [CleanItem] {
        cleanupCategories.first { $0.kind == .aiJunk }?.items ?? []
    }

    var smartCareReclaimableBytes: Int64 {
        cleanupSelectedBytes + purgeSelectedBytes + duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    init() {
        refreshCLIStatus()
    }

    func refreshCLIStatus() {
        cliInstalledPath = ShellRunner.findExecutable(named: "mymaccleaner") ?? ShellRunner.findExecutable(named: "mmc")
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - Smart Care 5-in-1 Scan

    func runSmartCareScan() async {
        guard !smartCarePhase.isBusy else { return }
        smartCarePhase = .scanning(progress: 0.08, status: "Scanning system, developer & AI caches…")
        let ignored = settings.ignoredPaths
        let purgeRoots = ScannerEngine.defaultPurgeRoots(customRoots: settings.customPurgeRoots)
        let ageDays = settings.purgeAgeThresholdDays
        let largeMB = settings.largeFileThresholdMB

        let cleanupResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanCleanupCategories(ignoredPaths: ignored)
        }.value
        cleanupCategories = cleanupResult
        cleanupPhase = .completed

        smartCarePhase = .scanning(progress: 0.28, status: "Checking project build artifacts…")
        let purgeResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanPurgeProjects(roots: purgeRoots, ageThresholdDays: ageDays, ignoredPaths: ignored)
        }.value
        purgeArtifacts = purgeResult
        purgePhase = .completed

        smartCarePhase = .scanning(progress: 0.48, status: "Running security & privacy checks…")
        let protResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanProtection()
        }.value
        threatFindings = protResult.threats
        privacyTraces = protResult.privacy
        protectionPhase = .completed

        smartCarePhase = .scanning(progress: 0.68, status: "Inspecting apps & startup items…")
        let appsResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanInstalledApps(ignoredPaths: ignored)
        }.value
        installedApps = appsResult
        let loginResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanLoginItems()
        }.value
        loginItems = loginResult
        loginItemsLoaded = true
        let brewResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.checkHomebrewUpdates()
        }.value
        homebrewInstalled = brewResult.brewInstalled
        homebrewUpdates = brewResult.updates
        updatesChecked = true
        appsPhase = .completed

        smartCarePhase = .scanning(progress: 0.86, status: "Looking for duplicate files & clutter…")
        let home = FileManager.default.homeDirectoryForCurrentUser
        let clutterRoots = [home.appendingPathComponent("Downloads"), home.appendingPathComponent("Documents"), home.appendingPathComponent("Desktop")]
        let dupResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanDuplicates(roots: clutterRoots, ignoredPaths: ignored)
        }.value
        duplicateGroups = dupResult
        let largeResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanLargeAndOld(roots: clutterRoots, thresholdMB: largeMB, ignoredPaths: ignored)
        }.value
        largeFiles = largeResult
        let dlResult = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanDownloads(ignoredPaths: ignored)
        }.value
        downloadItems = dlResult
        clutterPhase = .completed

        settings.lastSmartCareDate = Date()
        smartCarePhase = .completed
        showToast("Smart Care finished — \(ByteFormat.string(from: smartCareReclaimableBytes)) ready to review")
    }

    // MARK: - Cleanup & Purge

    func scanCleanup() async {
        cleanupPhase = .scanning(progress: 0.35, status: "Scanning caches, developer tools & Trash…")
        let ignored = settings.ignoredPaths
        let results = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanCleanupCategories(ignoredPaths: ignored)
        }.value
        cleanupCategories = results
        cleanupPhase = .completed
    }

    func executeCleanup() async {
        let selectedItems = cleanupCategories.flatMap { $0.items.filter(\.isSelected) }
        guard !selectedItems.isEmpty else { return }
        cleanupPhase = .cleaning(progress: 0.1, status: "Cleaning \(selectedItems.count) items…")

        let moveToTrash = settings.moveToTrashByDefault
        let result = await Task.detached(priority: .userInitiated) { () -> (Int64, Int, Set<String>, [String]) in
            var reclaimed: Int64 = 0
            var count = 0
            var removedIDs = Set<String>()
            var errors: [String] = []

            for item in selectedItems {
                if item.group == .trashBins {
                    let res = SafetyGuard.removeItem(at: item.url, moveToTrash: false)
                    switch res {
                    case .success(let bytes):
                        reclaimed += bytes
                        count += 1
                        removedIDs.insert(item.id)
                    case .failure(let err):
                        errors.append(err.localizedDescription)
                    }
                } else {
                    let res = SafetyGuard.removeItem(at: item.url, moveToTrash: moveToTrash)
                    switch res {
                    case .success(let bytes):
                        reclaimed += bytes
                        count += 1
                        removedIDs.insert(item.id)
                    case .failure(let err):
                        errors.append(err.localizedDescription)
                    }
                }
            }
            return (reclaimed, count, removedIDs, errors)
        }.value

        for i in cleanupCategories.indices {
            cleanupCategories[i].items.removeAll { result.2.contains($0.id) }
        }
        settings.totalReclaimedAllTime += result.0
        cleanupPhase = .cleaned(reclaimedBytes: result.0, itemCount: result.1)
        monitor.sample()
        if result.3.isEmpty {
            showToast("Cleaned \(ByteFormat.string(from: result.0)) (\(result.1) items)")
        } else {
            showToast("Cleaned \(result.1) items (\(result.3.count) skipped due to permissions)")
        }
    }

    func scanPurge(customRoot: URL? = nil) async {
        purgePhase = .scanning(progress: 0.3, status: "Scanning project build artifacts…")
        let roots: [URL]
        if let customRoot {
            customPurgeScanRoot = customRoot
            roots = [customRoot]
        } else {
            customPurgeScanRoot = nil
            roots = ScannerEngine.defaultPurgeRoots(customRoots: settings.customPurgeRoots)
        }
        let ageDays = settings.purgeAgeThresholdDays
        let ignored = settings.ignoredPaths
        let results = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanPurgeProjects(roots: roots, ageThresholdDays: ageDays, ignoredPaths: ignored)
        }.value
        purgeArtifacts = results
        purgePhase = .completed
    }

    func executePurge() async {
        let selected = purgeArtifacts.filter(\.isSelected)
        guard !selected.isEmpty else { return }
        purgePhase = .cleaning(progress: 0.2, status: "Removing \(selected.count) project artifacts…")
        let moveToTrash = settings.moveToTrashByDefault

        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Int, Set<String>) in
            var bytes: Int64 = 0
            var count = 0
            var ids = Set<String>()
            for artifact in selected {
                if case .success(let sz) = SafetyGuard.removeItem(at: artifact.artifactURL, moveToTrash: moveToTrash) {
                    bytes += sz
                    count += 1
                    ids.insert(artifact.id)
                }
            }
            return (bytes, count, ids)
        }.value

        purgeArtifacts.removeAll { res.2.contains($0.id) }
        settings.totalReclaimedAllTime += res.0
        purgePhase = .cleaned(reclaimedBytes: res.0, itemCount: res.1)
        monitor.sample()
        showToast("Purged \(ByteFormat.string(from: res.0)) across \(res.1) artifacts")
    }

    // MARK: - Protection

    func scanProtection() async {
        protectionPhase = .scanning(progress: 0.4, status: "Checking LaunchAgents, Daemons & privacy traces…")
        let result = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanProtection()
        }.value
        threatFindings = result.threats
        privacyTraces = result.privacy
        protectionPhase = .completed
    }

    func removeSelectedPrivacyTraces() async {
        let selected = privacyTraces.filter(\.isSelected)
        guard !selected.isEmpty else { return }
        let moveToTrash = settings.moveToTrashByDefault
        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Set<String>) in
            var reclaimed: Int64 = 0
            var ids = Set<String>()
            for trace in selected {
                if case .success(let sz) = SafetyGuard.removeItem(at: trace.url, moveToTrash: moveToTrash) {
                    reclaimed += sz
                    ids.insert(trace.id)
                }
            }
            return (reclaimed, ids)
        }.value
        privacyTraces.removeAll { res.1.contains($0.id) }
        settings.totalReclaimedAllTime += res.0
        showToast("Cleared \(ByteFormat.string(from: res.0)) in browser traces")
    }

    func removeSelectedThreats() async {
        let selected = threatFindings.filter(\.isSelected)
        guard !selected.isEmpty else { return }
        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Set<String>) in
            var reclaimed: Int64 = 0
            var ids = Set<String>()
            for item in selected {
                if case .success(let sz) = SafetyGuard.removeItem(at: item.url, moveToTrash: true) {
                    reclaimed += sz
                    ids.insert(item.id)
                }
            }
            return (reclaimed, ids)
        }.value
        threatFindings.removeAll { res.1.contains($0.id) }
        showToast("Moved \(res.1.count) flagged item(s) to Trash")
    }

    // MARK: - Performance

    func loadLoginItems() async {
        let items = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanLoginItems()
        }.value
        loginItems = items
        loginItemsLoaded = true
    }

    func runMaintenanceTask(id: String) async {
        guard let idx = maintenanceTasks.firstIndex(where: { $0.id == id }) else { return }
        maintenanceTasks[idx].isRunning = true
        maintenanceTasks[idx].lastStatus = "Running…"

        let status: String
        switch id {
        case "ram":
            let result = await Task.detached(priority: .userInitiated) {
                MacActions.runWithAdminPrompt(shellCommand: "/usr/sbin/purge")
            }.value
            monitor.sample()
            status = result.success ? "Inactive RAM released" : result.message
        case "dns":
            let result = await Task.detached(priority: .userInitiated) {
                MacActions.runWithAdminPrompt(shellCommand: "/usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder")
            }.value
            status = result.success ? "DNS cache flushed" : result.message
        case "quicklook":
            let result = await Task.detached(priority: .userInitiated) {
                ShellRunner.run("/usr/bin/qlmanage", arguments: ["-r", "cache"])
            }.value
            status = result.exitCode == 0 ? "Quick Look cache reset" : "Reset failed"
        case "launchservices":
            let result = await Task.detached(priority: .userInitiated) {
                ShellRunner.run(
                    "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
                    arguments: ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"],
                    timeout: 25
                )
            }.value
            status = result.exitCode == 0 ? "Launch Services rebuilt" : "Could not rebuild Launch Services"
        case "simulators":
            let result = await Task.detached(priority: .userInitiated) {
                ShellRunner.run("/usr/bin/xcrun", arguments: ["simctl", "delete", "unavailable"], timeout: 25)
            }.value
            status = result.exitCode == 0 ? "Unavailable simulators removed" : (result.output.isEmpty ? "xcrun simctl unavailable" : result.output)
        case "purgeable":
            monitor.sample()
            status = "\(ByteFormat.string(from: monitor.diskPurgeableBytes)) purgeable space reported by macOS"
        case "timemachine":
            let result = await Task.detached(priority: .userInitiated) {
                ShellRunner.run("/usr/bin/tmutil", arguments: ["listlocalsnapshots", "/"])
            }.value
            let lines = result.output.split(separator: "\n").filter { $0.contains("com.apple.TimeMachine") }
            status = lines.isEmpty ? "No local snapshots found" : "\(lines.count) local snapshot(s) found"
        case "spotlight":
            MacActions.openURL("x-apple.systempreferences:com.apple.Spotlight-Settings.extension")
            status = "Opened Spotlight settings"
        default:
            status = "Done"
        }

        if let finishIdx = maintenanceTasks.firstIndex(where: { $0.id == id }) {
            maintenanceTasks[finishIdx].isRunning = false
            maintenanceTasks[finishIdx].lastStatus = status
        }
        showToast(status)
    }

    // MARK: - Applications

    func scanApplications() async {
        appsPhase = .scanning(progress: 0.25, status: "Scanning installed applications…")
        let ignored = settings.ignoredPaths
        var apps = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanInstalledApps(ignoredPaths: ignored)
        }.value
        for i in apps.indices {
            apps[i].isRunning = MacActions.isAppRunning(bundleID: apps[i].bundleIdentifier, url: apps[i].url)
        }
        installedApps = apps

        appsPhase = .scanning(progress: 0.65, status: "Finding orphaned leftovers…")
        let leftovers = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanAppLeftovers(installedApps: apps, ignoredPaths: ignored)
        }.value
        appLeftovers = leftovers

        appsPhase = .scanning(progress: 0.85, status: "Checking Homebrew updates…")
        let brew = await Task.detached(priority: .userInitiated) {
            ScannerEngine.checkHomebrewUpdates()
        }.value
        homebrewInstalled = brew.brewInstalled
        homebrewUpdates = brew.updates
        updatesChecked = true
        appsPhase = .completed
    }

    func uninstallApp(_ app: InstalledApp) async {
        // Gracefully quit running app before removing its bundle & files
        if MacActions.isAppRunning(bundleID: app.bundleIdentifier, url: app.url) {
            MacActions.quitApp(bundleID: app.bundleIdentifier, url: app.url)
            try? await Task.sleep(for: .milliseconds(500))
        }

        let moveToTrash = settings.moveToTrashByDefault
        let selectedSupport = app.associatedFiles.filter(\.isSelected)
        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Int, Bool, [URL]) in
            var bytes: Int64 = 0
            var removed = 0
            var appRemoved = false
            var privilegedNeeded: [URL] = []

            if case .success(let sz) = SafetyGuard.removeItem(at: app.url, moveToTrash: moveToTrash) {
                bytes += sz
                removed += 1
                appRemoved = true
            } else if SafetyGuard.isSafeAppUninstallPath(app.url) {
                privilegedNeeded.append(app.url)
            }

            for f in selectedSupport {
                if f.requiresAdmin {
                    privilegedNeeded.append(f.url)
                    continue
                }
                if case .success(let sz) = SafetyGuard.removeItem(at: f.url, moveToTrash: moveToTrash) {
                    bytes += sz
                    removed += 1
                } else if SafetyGuard.isSafeAppUninstallPath(f.url) {
                    privilegedNeeded.append(f.url)
                }
            }
            return (bytes, removed, appRemoved, privilegedNeeded)
        }.value

        var totalBytes = res.0
        var totalRemoved = res.1
        var appGone = res.2

        if !res.3.isEmpty {
            let elevated = await Task.detached(priority: .userInitiated) {
                SafetyGuard.removePrivilegedUninstallItems(urls: res.3)
            }.value
            if elevated.success {
                totalRemoved += elevated.removed
                if res.3.contains(app.url) { appGone = true }
                totalBytes += selectedSupport.filter { res.3.contains($0.url) }.reduce(0) { $0 + $1.sizeBytes }
                if !res.2 && res.3.contains(app.url) {
                    totalBytes += app.appSizeBytes
                }
            }
        }

        if appGone {
            installedApps.removeAll { $0.id == app.id }
            settings.totalReclaimedAllTime += totalBytes
            let supportCount = max(0, totalRemoved - 1)
            showToast("Uninstalled \(app.name) and \(supportCount) associated file(s) (\(ByteFormat.string(from: totalBytes)))")
        } else {
            showToast("Could not uninstall \(app.name) — check permissions or close the app first")
        }
    }

    func resetApp(_ app: InstalledApp) async {
        if MacActions.isAppRunning(bundleID: app.bundleIdentifier, url: app.url) {
            MacActions.quitApp(bundleID: app.bundleIdentifier, url: app.url)
            try? await Task.sleep(for: .milliseconds(400))
        }
        let moveToTrash = settings.moveToTrashByDefault
        let selectedSupport = app.associatedFiles.filter(\.isSelected)
        guard !selectedSupport.isEmpty else {
            showToast("No associated files selected for \(app.name)")
            return
        }

        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Set<String>, [URL]) in
            var bytes: Int64 = 0
            var removedIDs = Set<String>()
            var privilegedNeeded: [URL] = []
            for f in selectedSupport {
                if f.requiresAdmin {
                    privilegedNeeded.append(f.url)
                    continue
                }
                if case .success(let sz) = SafetyGuard.removeItem(at: f.url, moveToTrash: moveToTrash) {
                    bytes += sz
                    removedIDs.insert(f.id)
                } else if SafetyGuard.isSafeAppUninstallPath(f.url) {
                    privilegedNeeded.append(f.url)
                }
            }
            return (bytes, removedIDs, privilegedNeeded)
        }.value

        var totalBytes = res.0
        var removedIDs = res.1
        if !res.2.isEmpty {
            let elevated = await Task.detached(priority: .userInitiated) {
                SafetyGuard.removePrivilegedUninstallItems(urls: res.2)
            }.value
            if elevated.success {
                for f in selectedSupport where res.2.contains(f.url) {
                    removedIDs.insert(f.id)
                    totalBytes += f.sizeBytes
                }
            }
        }

        if let idx = installedApps.firstIndex(where: { $0.id == app.id }) {
            installedApps[idx].associatedFiles.removeAll { removedIDs.contains($0.id) }
            installedApps[idx].isRunning = false
        }
        settings.totalReclaimedAllTime += totalBytes
        showToast("Reset \(app.name) — removed \(removedIDs.count) supporting file(s) (\(ByteFormat.string(from: totalBytes)))")
    }

    func removeSelectedLeftovers() async {
        let selected = appLeftovers.filter(\.isSelected)
        guard !selected.isEmpty else { return }
        let moveToTrash = settings.moveToTrashByDefault
        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Set<String>) in
            var bytes: Int64 = 0
            var ids = Set<String>()
            for item in selected {
                if case .success(let sz) = SafetyGuard.removeItem(at: item.url, moveToTrash: moveToTrash) {
                    bytes += sz
                    ids.insert(item.id)
                }
            }
            return (bytes, ids)
        }.value
        appLeftovers.removeAll { res.1.contains($0.id) }
        settings.totalReclaimedAllTime += res.0
        showToast("Removed \(res.1.count) leftover(s) (\(ByteFormat.string(from: res.0)))")
    }

    // MARK: - My Clutter

    func scanClutter(customRoot: URL? = nil) async {
        clutterPhase = .scanning(progress: 0.15, status: "Scanning large & old files…")
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots: [URL]
        if let customRoot {
            customClutterRoot = customRoot
            roots = [customRoot]
        } else {
            customClutterRoot = nil
            roots = [
                home.appendingPathComponent("Downloads"),
                home.appendingPathComponent("Documents"),
                home.appendingPathComponent("Desktop"),
                home.appendingPathComponent("Movies"),
                home.appendingPathComponent("Pictures")
            ]
        }
        let ignored = settings.ignoredPaths
        let threshold = settings.largeFileThresholdMB

        largeFiles = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanLargeAndOld(roots: roots, thresholdMB: threshold, ignoredPaths: ignored)
        }.value

        clutterPhase = .scanning(progress: 0.42, status: "Checking Downloads installers…")
        downloadItems = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanDownloads(ignoredPaths: ignored)
        }.value

        clutterPhase = .scanning(progress: 0.65, status: "Hashing duplicate files (SHA-256)…")
        duplicateGroups = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanDuplicates(roots: roots, ignoredPaths: ignored)
        }.value

        clutterPhase = .scanning(progress: 0.80, status: "Comparing similar photos…")
        similarImageGroups = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanSimilarImages(roots: roots, ignoredPaths: ignored)
        }.value

        clutterPhase = .scanning(progress: 0.92, status: "Finding empty folders…")
        emptyFolders = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanEmptyFolders(roots: roots, ignoredPaths: ignored)
        }.value

        clutterPhase = .completed
    }

    func removeEmptyFolders(_ items: [EmptyFolderItem]) async {
        guard !items.isEmpty else { return }
        let moveToTrash = settings.moveToTrashByDefault
        let removedPaths = await Task.detached(priority: .userInitiated) { () -> Set<String> in
            var paths = Set<String>()
            for item in items {
                if case .success = SafetyGuard.removeItem(at: item.url, moveToTrash: moveToTrash) {
                    paths.insert(item.url.path)
                }
            }
            return paths
        }.value
        emptyFolders.removeAll { removedPaths.contains($0.url.path) }
        showToast("Removed \(removedPaths.count) empty \(removedPaths.count == 1 ? "folder" : "folders")")
    }

    func removeClutterURLs(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        let moveToTrash = settings.moveToTrashByDefault
        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Set<String>) in
            var bytes: Int64 = 0
            var paths = Set<String>()
            for url in urls {
                if case .success(let sz) = SafetyGuard.removeItem(at: url, moveToTrash: moveToTrash) {
                    bytes += sz
                    paths.insert(url.path)
                }
            }
            return (bytes, paths)
        }.value

        largeFiles.removeAll { res.1.contains($0.url.path) }
        downloadItems.removeAll { res.1.contains($0.url.path) }
        for i in duplicateGroups.indices {
            duplicateGroups[i].items.removeAll { res.1.contains($0.url.path) }
        }
        duplicateGroups.removeAll { $0.items.count < 2 }
        for i in similarImageGroups.indices {
            similarImageGroups[i].items.removeAll { res.1.contains($0.url.path) }
        }
        similarImageGroups.removeAll { $0.items.count < 2 }

        settings.totalReclaimedAllTime += res.0
        monitor.sample()
        showToast("Removed \(res.1.count) \(res.1.count == 1 ? "file" : "files") (\(ByteFormat.string(from: res.0)))")
    }

    func autoSelectMacDuplicates() {
        for g in duplicateGroups.indices {
            let oldestID = duplicateGroups[g].items.min {
                ($0.modifiedDate ?? .distantFuture) < ($1.modifiedDate ?? .distantFuture)
            }?.id
            for i in duplicateGroups[g].items.indices {
                duplicateGroups[g].items[i].isSelected = (duplicateGroups[g].items[i].id != oldestID)
            }
        }
    }

    func deselectAllMacDuplicates() {
        for g in duplicateGroups.indices {
            for i in duplicateGroups[g].items.indices {
                duplicateGroups[g].items[i].isSelected = false
            }
        }
    }

    // MARK: - Apple Photos Duplicate Finder

    func refreshPhotoAuthState() {
        photoAuthState = PhotosDuplicateEngine.authorizationState()
    }

    func requestAndScanPhotoDuplicates() async {
        let state = await PhotosDuplicateEngine.requestAuthorization()
        photoAuthState = state
        if state == .authorized || state == .limited {
            await scanPhotoDuplicates()
        }
    }

    func scanPhotoDuplicates() async {
        photoAuthState = PhotosDuplicateEngine.authorizationState()
        guard photoAuthState == .authorized || photoAuthState == .limited else { return }
        photoScanPhase = .scanning(progress: 0.05, status: "Connecting to Photos Library…")
        let groups = await Task.detached(priority: .userInitiated) { [weak self] () -> [PhotoDuplicateGroup] in
            await PhotosDuplicateEngine.scanDuplicatePhotos { progress, status in
                Task { @MainActor [weak self] in
                    self?.photoScanPhase = .scanning(progress: progress, status: status)
                }
            }
        }.value
        photoDuplicateGroups = groups
        photoScanPhase = .completed
    }

    func autoSelectPhotoDuplicates() {
        for g in photoDuplicateGroups.indices {
            for i in photoDuplicateGroups[g].items.indices {
                photoDuplicateGroups[g].items[i].isSelected = !photoDuplicateGroups[g].items[i].isBestKeep
            }
        }
    }

    func deselectAllPhotoDuplicates() {
        for g in photoDuplicateGroups.indices {
            for i in photoDuplicateGroups[g].items.indices {
                photoDuplicateGroups[g].items[i].isSelected = false
            }
        }
    }

    func deleteSelectedPhotoDuplicates() async {
        let selectedItems = photoDuplicateGroups.flatMap { $0.items.filter(\.isSelected) }
        guard !selectedItems.isEmpty else { return }
        let ids = selectedItems.map(\.id)
        let bytesEstimate = selectedItems.reduce(0) { $0 + $1.fileSizeBytes }

        let result = await PhotosDuplicateEngine.deletePhotos(localIdentifiers: ids)
        switch result {
        case .success(let count):
            let idSet = Set(ids)
            for g in photoDuplicateGroups.indices {
                photoDuplicateGroups[g].items.removeAll { idSet.contains($0.id) }
            }
            photoDuplicateGroups.removeAll { $0.items.count < 2 }
            for g in photoDuplicateGroups.indices {
                if !photoDuplicateGroups[g].items.contains(where: \.isBestKeep),
                   !photoDuplicateGroups[g].items.isEmpty {
                    photoDuplicateGroups[g].items[0].isBestKeep = true
                    photoDuplicateGroups[g].items[0].isSelected = false
                }
            }
            if bytesEstimate > 0 {
                settings.totalReclaimedAllTime += bytesEstimate
            }
            showToast("Moved \(count) duplicate \(count == 1 ? "photo" : "photos") to Recently Deleted")
        case .failure(let error):
            showToast("Could not delete photos: \(error.localizedDescription)")
        }
    }

    // MARK: - Space Lens

    func scanSpaceLens(url: URL, push: Bool = false) async {
        spaceLensPhase = .scanning(progress: 0.4, status: "Mapping \(url.lastPathComponent)…")
        let ignored = settings.ignoredPaths
        let node = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanStorageNode(url: url, ignoredPaths: ignored)
        }.value
        if push {
            spaceLensStack.append(node)
        } else {
            spaceLensStack = [node]
        }
        spaceLensPhase = .completed
    }

    func popSpaceLens() {
        if spaceLensStack.count > 1 {
            spaceLensStack.removeLast()
        }
    }

    func removeSpaceLensNode(_ node: StorageNode) async {
        let moveToTrash = settings.moveToTrashByDefault
        let res = await Task.detached(priority: .userInitiated) {
            SafetyGuard.removeItem(at: node.url, moveToTrash: moveToTrash)
        }.value
        switch res {
        case .success(let bytes):
            settings.totalReclaimedAllTime += bytes
            showToast("Removed \(node.name) (\(ByteFormat.string(from: bytes)))")
            if let current = currentSpaceNode {
                await scanSpaceLens(url: current.url, push: false)
            }
            monitor.sample()
        case .failure(let err):
            showToast(err.localizedDescription)
        }
    }

    // MARK: - Cloud Cleanup

    func scanCloud() async {
        cloudPhase = .scanning(progress: 0.4, status: "Scanning local cloud drive caches…")
        let ignored = settings.ignoredPaths
        let results = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanCloudStorage(ignoredPaths: ignored)
        }.value
        cloudProviders = results
        cloudPhase = .completed
    }
}
