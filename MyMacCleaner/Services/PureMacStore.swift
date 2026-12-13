import Foundation
import SwiftUI
import Observation

@Observable
final class PureMacStore {
    var settings = AppSettings()
    let monitor = SystemMonitor()

    var selectedModule: NavigationModule = .smartCare
    var toastMessage: String?
    var toastStyle: ToastStyle = .success
    var isKeyboardLockActive: Bool = false

    // Smart Care
    var smartCarePhase: ScanPhase = .idle
    var smartCareStep: SmartCareStep = .overview
    var smartCareCleanProgress: SmartCareCleanProgress? = nil
    var lastCleanFailures: [CleanFailureItem] = []
    var lastCleanedSummary: (bytes: Int64, count: Int, skipped: Int)? = nil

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
    var protectionScannedPlistCount: Int = 0
    var protectionCheckedBrowsers: Int = 0
    var protectionLastScanDate: Date? = nil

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

    var allCleanupItems: [CleanItem] {
        cleanupCategories.flatMap(\.items)
    }

    var smartCareSelectedSafeItems: [CleanItem] {
        allCleanupItems.filter { $0.isSelected && SafetyAdvisor.assess(cleanItem: $0).level == .safe }
    }

    var smartCareSelectedSafeBytes: Int64 {
        smartCareSelectedSafeItems.reduce(0) { $0 + $1.sizeBytes }
    }

    var smartCareReviewItems: [CleanItem] {
        allCleanupItems.filter { SafetyAdvisor.assess(cleanItem: $0).level != .safe }
    }

    var smartCareReviewSelectedBytes: Int64 {
        smartCareReviewItems.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var smartCareTotalReviewCount: Int {
        smartCareReviewItems.count + purgeArtifacts.count + lastCleanFailures.count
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

    func showToast(_ message: String, style: ToastStyle = .success) {
        toastStyle = style
        toastMessage = message
        let delay: Double = (style == .success) ? 3.2 : 4.8
        Task {
            try? await Task.sleep(for: .seconds(delay))
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - Smart Care 5-in-1 Scan

    func runSmartCareScan() async {
        guard !smartCarePhase.isBusy else { return }
        smartCareStep = .overview
        lastCleanFailures = []
        lastCleanedSummary = nil
        smartCareCleanProgress = nil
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
        protectionScannedPlistCount = protResult.plistCount
        protectionCheckedBrowsers = protResult.browserLocationCount
        protectionLastScanDate = Date()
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

    func executeCleanup(fromSmartCare: Bool = false, itemsOverride: [CleanItem]? = nil) async {
        let selectedItems = itemsOverride ?? cleanupCategories.flatMap { $0.items.filter(\.isSelected) }
        guard !selectedItems.isEmpty else { return }

        let totalCount = selectedItems.count
        let moveToTrash = settings.moveToTrashByDefault
        var progressState = SmartCareCleanProgress(totalCount: totalCount)

        if fromSmartCare {
            withAnimation(.snappy(duration: 0.28)) {
                smartCareStep = .cleaning
            }
            smartCareCleanProgress = progressState
            smartCarePhase = .cleaning(progress: 0.02, status: "Preparing cleanup…")
        }
        cleanupPhase = .cleaning(progress: 0.02, status: "Cleaning \(totalCount) \(totalCount == 1 ? "item" : "items")…")

        var reclaimed: Int64 = 0
        var cleanedCount = 0
        var removedIDs = Set<String>()
        var failures: [CleanFailureItem] = []

        for (index, item) in selectedItems.enumerated() {
            progressState.currentItemName = item.name
            progressState.currentItemPath = item.url.path
            progressState.currentItemSizeBytes = item.sizeBytes
            if fromSmartCare {
                smartCareCleanProgress = progressState
            }

            let stepStart = Date()
            let shouldTrash = (item.group == .trashBins) ? false : moveToTrash
            let outcome = await Task.detached(priority: .userInitiated) {
                SafetyGuard.removeItem(at: item.url, moveToTrash: shouldTrash)
            }.value

            switch outcome {
            case .success(let bytes):
                let actualBytes = max(bytes, 0)
                reclaimed += actualBytes
                cleanedCount += 1
                removedIDs.insert(item.id)
                progressState.cleanedCount = cleanedCount
                progressState.cleanedBytes = reclaimed
                progressState.recentlyCleaned.insert(item.name, at: 0)
                if progressState.recentlyCleaned.count > 6 {
                    progressState.recentlyCleaned.removeLast()
                }
            case .failure(let err):
                let info = SafetyGuard.classifyFailure(error: err, url: item.url)
                failures.append(CleanFailureItem(
                    id: item.url.path,
                    name: item.name,
                    url: item.url,
                    sizeBytes: item.sizeBytes,
                    reason: info.reason,
                    permissionHint: info.permissionHint,
                    requiresFullDiskAccess: info.requiresFullDiskAccess,
                    requiresAdmin: info.requiresAdmin
                ))
                progressState.skippedCount = failures.count
            }

            progressState.processedCount = index + 1
            let frac = progressState.fraction
            cleanupPhase = .cleaning(progress: frac, status: "Cleaning \(item.name)… (\(index + 1)/\(totalCount))")
            if fromSmartCare {
                smartCareCleanProgress = progressState
                smartCarePhase = .cleaning(progress: frac, status: "Cleaned \(ByteFormat.compact(from: reclaimed)) · \(index + 1) of \(totalCount)")
            }

            // Gentle pacing when items finish instantly so the cleaning animation stays legible
            let elapsed = Date().timeIntervalSince(stepStart)
            if totalCount <= 40 && elapsed < 0.065 {
                let waitMs = Int((0.065 - elapsed) * 1000)
                try? await Task.sleep(for: .milliseconds(max(20, waitMs)))
            }
        }

        // Remove cleaned items from category lists
        for i in cleanupCategories.indices {
            cleanupCategories[i].items.removeAll { removedIDs.contains($0.id) }
        }

        // Keep any newly classified failures (replace old failure if retried/cleaned)
        let attemptedIDs = Set(selectedItems.map(\.id))
        lastCleanFailures.removeAll { attemptedIDs.contains($0.id) }
        lastCleanFailures.append(contentsOf: failures)

        settings.totalReclaimedAllTime += reclaimed
        lastCleanedSummary = (reclaimed, cleanedCount, failures.count)
        cleanupPhase = .cleaned(reclaimedBytes: reclaimed, itemCount: cleanedCount)
        monitor.sample()

        if fromSmartCare {
            smartCarePhase = .cleaned(reclaimedBytes: reclaimed, itemCount: cleanedCount)
            let hasReviewOrFailures = !lastCleanFailures.isEmpty || !smartCareReviewItems.isEmpty || !purgeArtifacts.isEmpty
            withAnimation(.snappy(duration: 0.32)) {
                smartCareStep = hasReviewOrFailures ? .review : .done
            }
        }

        // Avoid stacking a redundant toast on top of Smart Care's Review / Done screens
        if !fromSmartCare {
            if failures.isEmpty {
                showToast(
                    "Cleaned \(ByteFormat.string(from: reclaimed)) (\(cleanedCount) \(cleanedCount == 1 ? "item" : "items"))",
                    style: .success
                )
            } else {
                let firstHint = failures.first?.permissionHint ?? "permission"
                let extra = failures.count == 1 ? "needs \(firstHint)" : "\(failures.count) need review/permissions"
                showToast(
                    "Cleaned \(cleanedCount) \(cleanedCount == 1 ? "item" : "items") · \(failures.first?.name ?? "Item") \(extra)",
                    style: .warning
                )
            }
        }
    }

    func retryCleanFailure(_ failure: CleanFailureItem, withAdmin: Bool) async {
        let moveToTrash = settings.moveToTrashByDefault
        if withAdmin {
            let res = await Task.detached(priority: .userInitiated) {
                SafetyGuard.removePrivilegedUninstallItems(urls: [failure.url])
            }.value
            let stdPath = failure.url.standardizedFileURL.path
            if res.removedPaths.contains(stdPath) || !FileManager.default.fileExists(atPath: stdPath) {
                lastCleanFailures.removeAll { $0.id == failure.id }
                for i in cleanupCategories.indices {
                    cleanupCategories[i].items.removeAll { $0.id == failure.id }
                }
                settings.totalReclaimedAllTime += failure.sizeBytes
                monitor.sample()
                showToast("Removed \(failure.name) (\(ByteFormat.compact(from: failure.sizeBytes)))", style: .success)
            } else {
                showToast("Could not remove \(failure.name): \(res.message)", style: .warning)
            }
        } else {
            let res = await Task.detached(priority: .userInitiated) {
                SafetyGuard.removeItem(at: failure.url, moveToTrash: moveToTrash)
            }.value
            switch res {
            case .success(let bytes):
                lastCleanFailures.removeAll { $0.id == failure.id }
                for i in cleanupCategories.indices {
                    cleanupCategories[i].items.removeAll { $0.id == failure.id }
                }
                settings.totalReclaimedAllTime += max(bytes, 0)
                monitor.sample()
                showToast("Removed \(failure.name) (\(ByteFormat.compact(from: max(bytes, 0))))", style: .success)
            case .failure(let err):
                let info = SafetyGuard.classifyFailure(error: err, url: failure.url)
                if let idx = lastCleanFailures.firstIndex(where: { $0.id == failure.id }) {
                    lastCleanFailures[idx] = CleanFailureItem(
                        id: failure.id,
                        name: failure.name,
                        url: failure.url,
                        sizeBytes: failure.sizeBytes,
                        reason: info.reason,
                        permissionHint: info.permissionHint,
                        requiresFullDiskAccess: info.requiresFullDiskAccess,
                        requiresAdmin: info.requiresAdmin
                    )
                }
                showToast("\(failure.name) still blocked — \(info.permissionHint)", style: .warning)
            }
        }
    }

    func excludeCleanPath(_ path: String, displayName: String? = nil) {
        settings.addIgnoredPath(path)
        for i in cleanupCategories.indices {
            cleanupCategories[i].items.removeAll { $0.url.path == path || $0.id == path }
        }
        lastCleanFailures.removeAll { $0.url.path == path || $0.id == path }
        purgeArtifacts.removeAll { $0.artifactURL.path == path || $0.id == path }
        showToast("Excluded \(displayName ?? URL(fileURLWithPath: path).lastPathComponent) from cleaning", style: .success)
    }

    func setCleanItemSelection(id: String, isSelected: Bool) {
        for i in cleanupCategories.indices {
            if let j = cleanupCategories[i].items.firstIndex(where: { $0.id == id }) {
                cleanupCategories[i].items[j].isSelected = isSelected
                return
            }
        }
    }

    func setPurgeArtifactSelection(id: String, isSelected: Bool) {
        if let idx = purgeArtifacts.firstIndex(where: { $0.id == id }) {
            purgeArtifacts[idx].isSelected = isSelected
        }
    }

    func executeSmartCareApproved(cleanItems: [CleanItem], purgeItems: [PurgeArtifact]) async {
        // Combine approved review items and approved project artifacts into one animated pass
        var combined = cleanItems
        for artifact in purgeItems {
            combined.append(CleanItem(
                name: "\(artifact.projectName) / \(artifact.artifactName)",
                detail: "Project build artifact (\(artifact.ageDays)d old)",
                url: artifact.artifactURL,
                sizeBytes: artifact.sizeBytes,
                modifiedDate: artifact.lastModified,
                group: .devTools,
                isPreselected: true
            ))
        }
        guard !combined.isEmpty else { return }
        await executeCleanup(fromSmartCare: true, itemsOverride: combined)
        // Remove any purge artifacts whose paths no longer exist on disk
        let fm = FileManager.default
        purgeArtifacts.removeAll { !fm.fileExists(atPath: $0.artifactURL.path) }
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
        guard !protectionPhase.isBusy else { return }
        let start = Date()
        protectionPhase = .scanning(progress: 0.25, status: "Inspecting LaunchAgents & LaunchDaemons…")
        let result = await Task.detached(priority: .userInitiated) {
            ScannerEngine.scanProtection()
        }.value

        protectionPhase = .scanning(progress: 0.72, status: "Checking \(result.plistCount) startup items & \(result.browserLocationCount) browser locations…")
        let elapsed = Date().timeIntervalSince(start)
        if elapsed < 0.55 {
            let waitMs = Int((0.55 - elapsed) * 1000)
            try? await Task.sleep(for: .milliseconds(max(120, waitMs)))
        }

        threatFindings = result.threats
        privacyTraces = result.privacy
        protectionScannedPlistCount = result.plistCount
        protectionCheckedBrowsers = result.browserLocationCount
        protectionLastScanDate = Date()
        protectionPhase = .completed

        let threatWord = result.threats.count == 1 ? "threat" : "threats"
        let traceWord = result.privacy.count == 1 ? "trace" : "traces"
        showToast(
            "Security scan complete — \(result.plistCount) startup items checked, \(result.threats.count) \(threatWord), \(result.privacy.count) browser \(traceWord)",
            style: result.threats.isEmpty ? .success : .warning
        )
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

    func pruneMissingInstalledApps() {
        let fm = FileManager.default
        installedApps.removeAll { !fm.fileExists(atPath: $0.url.path) }
    }

    func uninstallApp(_ app: InstalledApp) async {
        // Gracefully quit running app before removing its bundle & files
        if MacActions.isAppRunning(bundleID: app.bundleIdentifier, url: app.url) {
            MacActions.quitApp(bundleID: app.bundleIdentifier, url: app.url)
            try? await Task.sleep(for: .milliseconds(500))
        }

        let moveToTrash = settings.moveToTrashByDefault
        let selectedSupport = app.associatedFiles.filter(\.isSelected)
        let res = await Task.detached(priority: .userInitiated) { () -> (Int64, Int, Bool, [URL], [String]) in
            var bytes: Int64 = 0
            var removed = 0
            var appRemoved = false
            var privilegedNeeded: [URL] = []
            var notes: [String] = []

            switch SafetyGuard.removeItem(at: app.url, moveToTrash: moveToTrash) {
            case .success(let sz):
                bytes += sz
                removed += 1
                appRemoved = true
            case .failure(let err):
                if SafetyGuard.isSafeAppUninstallPath(app.url) {
                    privilegedNeeded.append(app.url)
                } else {
                    notes.append(err.localizedDescription)
                }
            }

            for f in selectedSupport {
                if f.requiresAdmin {
                    privilegedNeeded.append(f.url)
                    continue
                }
                switch SafetyGuard.removeItem(at: f.url, moveToTrash: moveToTrash) {
                case .success(let sz):
                    bytes += sz
                    removed += 1
                case .failure(let err):
                    if SafetyGuard.isSafeAppUninstallPath(f.url) {
                        privilegedNeeded.append(f.url)
                    } else {
                        notes.append("\(f.url.lastPathComponent): \(err.localizedDescription)")
                    }
                }
            }
            return (bytes, removed, appRemoved, privilegedNeeded, notes)
        }.value

        var totalBytes = res.0
        var totalRemoved = res.1
        var adminMessage: String? = nil
        var skippedSupportCount = 0

        if !res.3.isEmpty {
            let elevated = await Task.detached(priority: .userInitiated) {
                SafetyGuard.removePrivilegedUninstallItems(urls: res.3)
            }.value
            totalRemoved += elevated.removedPaths.count
            let appStdPath = app.url.standardizedFileURL.path
            if !res.2 && elevated.removedPaths.contains(appStdPath) {
                totalBytes += app.appSizeBytes
            }
            totalBytes += selectedSupport
                .filter { elevated.removedPaths.contains($0.url.standardizedFileURL.path) }
                .reduce(0) { $0 + $1.sizeBytes }
            skippedSupportCount = elevated.failedPaths.filter { $0 != appStdPath }.count
            if !elevated.success {
                adminMessage = elevated.message
            }
        }

        // Always trust ground truth on disk so stale apps never remain listed after removal
        let appStillExists = FileManager.default.fileExists(atPath: app.url.path)
        pruneMissingInstalledApps()

        if !appStillExists {
            installedApps.removeAll { $0.id == app.id || $0.url.standardizedFileURL.path == app.url.standardizedFileURL.path }
            settings.totalReclaimedAllTime += totalBytes
            let supportCount = max(0, totalRemoved - 1)
            let fileWord = supportCount == 1 ? "file" : "files"
            if skippedSupportCount > 0 {
                showToast(
                    "Uninstalled \(app.name) (\(skippedSupportCount) protected \(skippedSupportCount == 1 ? "file" : "files") skipped)",
                    style: .warning
                )
            } else {
                showToast(
                    "Uninstalled \(app.name) and \(supportCount) associated \(fileWord) (\(ByteFormat.string(from: totalBytes)))",
                    style: .success
                )
            }
        } else {
            let detail = adminMessage ?? res.4.first ?? "check permissions or close the app first"
            showToast("Could not uninstall \(app.name) — \(detail)", style: .error)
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
            for f in selectedSupport where elevated.removedPaths.contains(f.url.standardizedFileURL.path) {
                removedIDs.insert(f.id)
                totalBytes += f.sizeBytes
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

    func togglePhotoDuplicateSelection(groupID: String, photoID: String) {
        guard let g = photoDuplicateGroups.firstIndex(where: { $0.id == groupID }),
              let i = photoDuplicateGroups[g].items.firstIndex(where: { $0.id == photoID }) else { return }
        photoDuplicateGroups[g].items[i].isSelected.toggle()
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
