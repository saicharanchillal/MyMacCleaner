import Foundation
import SwiftUI
import Observation

// MARK: - Sidebar Sections & Navigation

enum SidebarSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case maintain = "Maintain"
    case organize = "Organize"
    case utilities = "Utilities"

    var id: String { rawValue }
}

enum NavigationModule: String, CaseIterable, Identifiable, Hashable {
    case smartCare = "Smart Care"
    case cleanup = "Cleanup"
    case protection = "Protection"
    case performance = "Performance"
    case applications = "Applications"
    case myClutter = "My Clutter"
    case spaceLens = "Space Lens"
    case cloudCleanup = "Cloud Cleanup"
    case myTools = "Tools"
    case settings = "Settings"

    var id: String { rawValue }

    var section: SidebarSection {
        switch self {
        case .smartCare: .overview
        case .cleanup, .protection, .performance: .maintain
        case .applications, .myClutter, .spaceLens, .cloudCleanup: .organize
        case .myTools, .settings: .utilities
        }
    }

    static func modules(in section: SidebarSection) -> [NavigationModule] {
        switch section {
        case .overview: [.smartCare]
        case .maintain: [.cleanup, .protection, .performance]
        case .organize: [.applications, .myClutter, .spaceLens, .cloudCleanup]
        case .utilities: [.myTools, .settings]
        }
    }

    static var primaryModules: [NavigationModule] {
        [.smartCare, .cleanup, .protection, .performance, .applications, .myClutter, .spaceLens, .cloudCleanup, .myTools]
    }

    /// Clean native Apple SF Symbols (System Settings / Disk Utility visual language)
    var systemImage: String {
        switch self {
        case .smartCare: "gauge.with.dots.needle.67percent"
        case .cleanup: "trash"
        case .protection: "checkmark.shield"
        case .performance: "speedometer"
        case .applications: "square.grid.2x2"
        case .myClutter: "doc.on.doc"
        case .spaceLens: "internaldrive"
        case .cloudCleanup: "icloud"
        case .myTools: "wrench.and.screwdriver"
        case .settings: "gearshape"
        }
    }

    var subtitle: String {
        switch self {
        case .smartCare: "Unified checkup across storage, security, performance, and apps"
        case .cleanup: "System junk, developer & coding caches, terminal junk, and project artifacts"
        case .protection: "Launch agents, browser privacy traces, and permissions"
        case .performance: "Live system telemetry, maintenance scripts, and login items"
        case .applications: "Complete uninstaller, leftover cleanup, reset, and Homebrew updates"
        case .myClutter: "Large files, downloads, duplicates, similar photos, and empty folders"
        case .spaceLens: "Interactive storage map for inspecting disk usage"
        case .cloudCleanup: "Review cached files in iCloud Drive, Google Drive, OneDrive, and Dropbox"
        case .myTools: "Display clean mode, macOS utilities, and command-line companion"
        case .settings: "Ignore list, removal behavior, and scan thresholds"
        }
    }

    /// Restraint-first Apple semantic system colors (matching System Settings icons)
    var primaryAccent: Color {
        switch self {
        case .smartCare: .blue
        case .cleanup: .teal
        case .protection: .red
        case .performance: .indigo
        case .applications: .green
        case .myClutter: .orange
        case .spaceLens: .cyan
        case .cloudCleanup: .blue
        case .myTools: .gray
        case .settings: .gray
        }
    }

    var accentColors: [Color] {
        [primaryAccent]
    }
}

// MARK: - Removal Safety & Recommendations

nonisolated enum RemovalSafety: String, CaseIterable, Identifiable, Sendable {
    case safe = "Safe"
    case caution = "Review"
    case keep = "Keep"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .safe: "Safe to Remove"
        case .caution: "Review First"
        case .keep: "Not Recommended"
        }
    }

    var systemImage: String {
        switch self {
        case .safe: "checkmark.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .keep: "hand.raised.fill"
        }
    }

    var color: Color {
        switch self {
        case .safe: .green
        case .caution: .orange
        case .keep: .red
        }
    }
}

nonisolated struct SafetyAssessment: Hashable, Sendable {
    let level: RemovalSafety
    let reason: String
}

nonisolated enum SafetyAdvisor {
    static func assess(cleanItem item: CleanItem) -> SafetyAssessment {
        let lowerName = item.name.lowercased()
        let lowerPath = item.url.path.lowercased()

        // High-caution / Keep items
        if lowerName.contains("docker data") || lowerPath.contains("com.docker.docker/data/vms") {
            return SafetyAssessment(
                level: .keep,
                reason: "Contains Docker images, containers, and database volumes — deleting wipes local containers."
            )
        }
        if lowerName.contains("ollama models") || lowerName.contains("lm studio models") {
            return SafetyAssessment(
                level: .caution,
                reason: "Large downloaded LLM weights. Only remove if you no longer use these models locally."
            )
        }
        if lowerName.contains("xcode archives") {
            return SafetyAssessment(
                level: .caution,
                reason: "Past .xcarchive builds used for App Store submission and crash symbolication."
            )
        }
        if lowerName.contains("mail attachments") {
            return SafetyAssessment(
                level: .caution,
                reason: "Local attachment copies. Mail can re-download from IMAP, though offline access is cleared."
            )
        }
        if lowerName.contains("maven") || lowerName.contains("nuget") || lowerName.contains("pub cache") || lowerName.contains("playwright") || lowerName.contains("puppeteer") || lowerName.contains("terraform") {
            return SafetyAssessment(
                level: .caution,
                reason: "Reusable dependency/browser cache; safe to remove, but projects will re-download it later."
            )
        }
        if lowerName.contains("saved app states") || lowerName.contains("saved sessions") || lowerName.contains("less history") || lowerName.contains("http storages") || lowerName.contains("webkit") {
            return SafetyAssessment(
                level: .caution,
                reason: "Stores window restoration, session history, or site logins/storage for apps."
            )
        }
        if lowerName.contains("broken plist") || lowerName.contains("empty preference") || item.detail.lowercased().contains("corrupted") {
            return SafetyAssessment(
                level: .safe,
                reason: "Corrupted or empty preference file — macOS will regenerate a clean copy if needed."
            )
        }
        if lowerName.contains("huggingface") || lowerName.contains("codex") {
            return SafetyAssessment(
                level: .caution,
                reason: "Contains cached AI models or local assistant state. Review before removing."
            )
        }
        if item.group == .trashBins {
            return SafetyAssessment(
                level: .caution,
                reason: "Items already in Trash — review before permanently emptying."
            )
        }
        if lowerName.contains("deriveddata") || lowerName.contains("module cache") || lowerName.contains("previews") || lowerName.contains("devicesupport") || lowerName.contains("coreSimulator".lowercased()) {
            return SafetyAssessment(
                level: .safe,
                reason: "Auto-regenerated Xcode build/symbol cache. Safe to reclaim disk space."
            )
        }
        if lowerName.contains("logs") || lowerName.contains("crash") || lowerName.contains("zcompdump") || lowerName.contains("cache") || lowerName.contains("store") || lowerName.contains("temp") {
            return SafetyAssessment(
                level: .safe,
                reason: "Temporary cache or diagnostic log that rebuilds automatically when needed."
            )
        }
        return SafetyAssessment(
            level: item.isPreselected ? .safe : .caution,
            reason: item.isPreselected ? "Safe-to-remove cached data." : "Review contents before removing."
        )
    }

    static func assess(purgeArtifact artifact: PurgeArtifact, thresholdDays: Int) -> SafetyAssessment {
        if artifact.isRecent {
            return SafetyAssessment(
                level: .caution,
                reason: "Modified \(artifact.ageDays) \(artifact.ageDays == 1 ? "day" : "days") ago — likely an active project. Removing triggers a full rebuild."
            )
        }
        if artifact.ageDays >= thresholdDays {
            return SafetyAssessment(
                level: .safe,
                reason: "Stale build artifact untouched for \(artifact.ageDays) days. Regenerates with your build tool."
            )
        }
        return SafetyAssessment(
            level: .caution,
            reason: "Modified within the last \(thresholdDays) days. Review before purging."
        )
    }

    static func assess(app: InstalledApp) -> SafetyAssessment {
        let bid = app.bundleIdentifier?.lowercased() ?? ""
        let path = app.url.path.lowercased()
        if path.hasPrefix("/system/") || bid.hasPrefix("com.apple.") {
            return SafetyAssessment(
                level: .keep,
                reason: "Built-in Apple system application. Do not uninstall."
            )
        }
        if path.contains("xcode.app") || bid.contains("com.apple.dt.") {
            return SafetyAssessment(
                level: .keep,
                reason: "Core developer toolchain required for macOS/iOS builds."
            )
        }
        if app.isRunning {
            return SafetyAssessment(
                level: .caution,
                reason: "Currently running. MyMacCleaner will quit it before uninstalling or resetting."
            )
        }
        if app.requiresAdminForAnySelected {
            return SafetyAssessment(
                level: .caution,
                reason: "Includes system-level helper tools, daemons, or receipts requiring admin approval."
            )
        }
        return SafetyAssessment(
            level: .safe,
            reason: "Standard third-party app. Safe to uninstall or reset if no longer needed."
        )
    }

    static func assess(associatedFile file: AppAssociatedFile) -> SafetyAssessment {
        let label = file.kindLabel.lowercased()
        if label.contains("daemon") || label.contains("extension") || label.contains("privileged") {
            return SafetyAssessment(
                level: .caution,
                reason: "System-level background helper or extension. Remove only when fully uninstalling this app."
            )
        }
        if label.contains("receipt") || file.requiresAdmin {
            return SafetyAssessment(
                level: .caution,
                reason: "Installer receipt or system-protected file requiring administrator permission."
            )
        }
        if label.contains("application support") || label.contains("containers") || label.contains("group containers") {
            return SafetyAssessment(
                level: .safe,
                reason: "App data/settings folder. Safe when uninstalling; resets app data if resetting."
            )
        }
        return SafetyAssessment(
            level: .safe,
            reason: "Regenerable app cache, log, or preference file."
        )
    }
}

// MARK: - Scan Phase & Smart Care Flow

enum ToastStyle: Equatable {
    case success
    case warning
    case error

    var systemImage: String {
        switch self {
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}

enum SmartCareStep: Equatable {
    case overview
    case cleaning
    case review
    case done
}

struct SmartCareCleanProgress: Equatable {
    var currentItemName: String = ""
    var currentItemPath: String = ""
    var currentItemSizeBytes: Int64 = 0
    var processedCount: Int = 0
    var totalCount: Int = 0
    var cleanedCount: Int = 0
    var cleanedBytes: Int64 = 0
    var skippedCount: Int = 0
    var recentlyCleaned: [String] = []

    var fraction: Double {
        guard totalCount > 0 else { return 0 }
        return min(1.0, Double(processedCount) / Double(totalCount))
    }
}

nonisolated struct CleanFailureItem: Identifiable, Hashable, Sendable {
    let id: String // url.path
    let name: String
    let url: URL
    let sizeBytes: Int64
    let reason: String
    let permissionHint: String
    let requiresFullDiskAccess: Bool
    let requiresAdmin: Bool
}

enum ScanPhase: Equatable {
    case idle
    case scanning(progress: Double, status: String)
    case completed
    case cleaning(progress: Double, status: String)
    case cleaned(reclaimedBytes: Int64, itemCount: Int)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .scanning, .cleaning: true
        default: false
        }
    }

    var hasResults: Bool {
        switch self {
        case .completed, .cleaned: true
        default: false
        }
    }
}

// MARK: - Cleanup Models

nonisolated enum CleanupGroupKind: String, CaseIterable, Identifiable, Sendable {
    case systemJunk = "System Junk"
    case devTools = "Coding & Dev Junk"
    case terminalJunk = "Terminal & Shell Junk"
    case aiJunk = "AI Tool Caches"
    case mailAttachments = "Mail Attachments"
    case trashBins = "Trash"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .systemJunk: "internaldrive"
        case .devTools: "hammer"
        case .terminalJunk: "terminal"
        case .aiJunk: "cpu"
        case .mailAttachments: "paperclip"
        case .trashBins: "trash"
        }
    }

    var description: String {
        switch self {
        case .systemJunk: "User caches, logs, crash reports, broken preferences & WebKit data"
        case .devTools: "Xcode, Simulators, SwiftPM, npm, Yarn, pnpm, pip, Cargo, Go, Gradle, Maven, Docker & IDEs"
        case .terminalJunk: "Shell sessions, zcompdump, Homebrew logs, npm logs, ~/.cache, Kubernetes, Terraform & temp files"
        case .aiJunk: "Claude, Cursor, Windsurf, Copilot, Ollama & HuggingFace local caches"
        case .mailAttachments: "Locally cached copies of email attachments"
        case .trashBins: "Items waiting in macOS Trash"
        }
    }

    var accentColor: Color {
        switch self {
        case .systemJunk: .blue
        case .devTools: .indigo
        case .terminalJunk: .teal
        case .aiJunk: .purple
        case .mailAttachments: .cyan
        case .trashBins: .orange
        }
    }
}

nonisolated struct CleanItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let detail: String
    let url: URL
    let sizeBytes: Int64
    let modifiedDate: Date?
    let group: CleanupGroupKind
    let isPreselected: Bool
    var isSelected: Bool

    init(
        name: String,
        detail: String,
        url: URL,
        sizeBytes: Int64,
        modifiedDate: Date? = nil,
        group: CleanupGroupKind,
        isPreselected: Bool = true
    ) {
        self.id = url.path
        self.name = name
        self.detail = detail
        self.url = url
        self.sizeBytes = sizeBytes
        self.modifiedDate = modifiedDate
        self.group = group
        self.isPreselected = isPreselected
        self.isSelected = isPreselected
    }
}

nonisolated struct CleanupCategoryResult: Identifiable, Hashable, Sendable {
    var id: CleanupGroupKind { kind }
    let kind: CleanupGroupKind
    var items: [CleanItem]

    var totalBytes: Int64 { items.reduce(0) { $0 + $1.sizeBytes } }
    var selectedBytes: Int64 { items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes } }
    var selectedCount: Int { items.filter(\.isSelected).count }
    var allSelected: Bool { !items.isEmpty && items.allSatisfy(\.isSelected) }
}

// MARK: - Project Artifact Purge Models

nonisolated struct PurgeArtifact: Identifiable, Hashable, Sendable {
    let id: String
    let projectName: String
    let projectURL: URL
    let artifactName: String
    let artifactURL: URL
    let sizeBytes: Int64
    let lastModified: Date
    let ageDays: Int
    var isSelected: Bool

    init(
        projectName: String,
        projectURL: URL,
        artifactName: String,
        artifactURL: URL,
        sizeBytes: Int64,
        lastModified: Date,
        ageThresholdDays: Int
    ) {
        self.id = artifactURL.path
        self.projectName = projectName
        self.projectURL = projectURL
        self.artifactName = artifactName
        self.artifactURL = artifactURL
        self.sizeBytes = sizeBytes
        self.lastModified = lastModified
        let days = max(0, Calendar.current.dateComponents([.day], from: lastModified, to: Date()).day ?? 0)
        self.ageDays = days
        self.isSelected = days >= ageThresholdDays
    }

    var isRecent: Bool { ageDays < 7 }
}

// MARK: - Applications Models

nonisolated struct AppAssociatedFile: Identifiable, Hashable, Sendable {
    let id: String
    let kindLabel: String
    let url: URL
    let sizeBytes: Int64
    let requiresAdmin: Bool
    var isSelected: Bool

    init(kindLabel: String, url: URL, sizeBytes: Int64, requiresAdmin: Bool = false, isSelected: Bool = true) {
        self.id = url.path
        self.kindLabel = kindLabel
        self.url = url
        self.sizeBytes = sizeBytes
        self.requiresAdmin = requiresAdmin
        self.isSelected = isSelected
    }
}

nonisolated struct InstalledApp: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let bundleIdentifier: String?
    let version: String
    let url: URL
    let appSizeBytes: Int64
    let lastUsedDate: Date?
    let architecture: String
    var isRunning: Bool
    var associatedFiles: [AppAssociatedFile]
    var isSelected: Bool = false

    var totalSizeBytes: Int64 {
        appSizeBytes + associatedFiles.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedAssociatedBytes: Int64 {
        associatedFiles.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var leftoversSizeBytes: Int64 {
        associatedFiles.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedAssociatedCount: Int {
        associatedFiles.filter(\.isSelected).count
    }

    var requiresAdminForAnySelected: Bool {
        associatedFiles.contains { $0.isSelected && $0.requiresAdmin }
    }
}

nonisolated struct AppLeftover: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let sourceLabel: String
    let url: URL
    let sizeBytes: Int64
    let modifiedDate: Date?
    var isSelected: Bool = true

    init(name: String, sourceLabel: String, url: URL, sizeBytes: Int64, modifiedDate: Date?) {
        self.id = url.path
        self.name = name
        self.sourceLabel = sourceLabel
        self.url = url
        self.sizeBytes = sizeBytes
        self.modifiedDate = modifiedDate
    }
}

nonisolated struct HomebrewUpdateItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let installedVersion: String
    let currentVersion: String
    let isCask: Bool
}

// MARK: - My Clutter Models

nonisolated enum ClutterCategory: String, CaseIterable, Identifiable, Sendable {
    case largeAndOld = "Large & Old"
    case duplicates = "Duplicates"
    case similarImages = "Photos"
    case downloads = "Downloads"
    case emptyFolders = "Empty"
    case aiClutter = "AI Caches"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .largeAndOld: "doc.badge.clock"
        case .duplicates: "doc.on.doc"
        case .similarImages: "photo.on.rectangle.angled"
        case .downloads: "arrow.down.circle"
        case .emptyFolders: "folder"
        case .aiClutter: "cpu"
        }
    }
}

nonisolated struct ClutterItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: URL
    let sizeBytes: Int64
    let modifiedDate: Date?
    let fileKind: String
    let category: ClutterCategory
    var isSelected: Bool = false

    init(
        name: String,
        url: URL,
        sizeBytes: Int64,
        modifiedDate: Date?,
        fileKind: String,
        category: ClutterCategory,
        isSelected: Bool = false
    ) {
        self.id = url.path
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.modifiedDate = modifiedDate
        self.fileKind = fileKind
        self.category = category
        self.isSelected = isSelected
    }
}

nonisolated struct DuplicateGroup: Identifiable, Hashable, Sendable {
    let id: String
    let fileSize: Int64
    var items: [ClutterItem]

    var reclaimableBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }
}

nonisolated struct SimilarImageGroup: Identifiable, Hashable, Sendable {
    let id: String
    var items: [ClutterItem]

    var reclaimableBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }
}

// MARK: - Apple Photos Duplicate Models

nonisolated enum PhotoLibraryAuthState: String, Sendable {
    case notDetermined
    case authorized
    case limited
    case denied
}

nonisolated struct PhotoDuplicateItem: Identifiable, Hashable, Sendable {
    let id: String // PHAsset.localIdentifier
    let filename: String
    let pixelWidth: Int
    let pixelHeight: Int
    let fileSizeBytes: Int64
    let creationDate: Date?
    let isFavorite: Bool
    var isBestKeep: Bool
    var isSelected: Bool

    var resolutionText: String {
        guard pixelWidth > 0 && pixelHeight > 0 else { return "Unknown size" }
        return "\(pixelWidth)×\(pixelHeight)"
    }
}

nonisolated struct PhotoDuplicateGroup: Identifiable, Hashable, Sendable {
    let id: String
    let isExactMatch: Bool
    var items: [PhotoDuplicateItem]

    var reclaimableBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.fileSizeBytes }
    }

    var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }

    var selectedCount: Int {
        items.filter(\.isSelected).count
    }
}

nonisolated struct EmptyFolderItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: URL
    let modifiedDate: Date?
    var isSelected: Bool = false

    init(url: URL, modifiedDate: Date?) {
        self.id = url.path
        self.name = url.lastPathComponent
        self.url = url
        self.modifiedDate = modifiedDate
    }
}

// MARK: - Space Lens Models

nonisolated struct StorageNode: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: URL
    let sizeBytes: Int64
    let isDirectory: Bool
    let itemCount: Int
    var children: [StorageNode]

    init(
        url: URL,
        name: String? = nil,
        sizeBytes: Int64,
        isDirectory: Bool,
        itemCount: Int = 0,
        children: [StorageNode] = []
    ) {
        self.id = url.path
        self.name = name ?? url.lastPathComponent
        self.url = url
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.itemCount = itemCount
        self.children = children
    }
}

// MARK: - Protection Models

nonisolated enum ThreatSeverity: String, Sendable {
    case low = "Review"
    case medium = "Suspicious"
    case high = "High Risk"

    var color: Color {
        switch self {
        case .low: .yellow
        case .medium: .orange
        case .high: .red
        }
    }
}

nonisolated struct ThreatFinding: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let reason: String
    let category: String
    let severity: ThreatSeverity
    let url: URL
    let sizeBytes: Int64
    var isSelected: Bool = false
}

nonisolated struct PrivacyTraceItem: Identifiable, Hashable, Sendable {
    let id: String
    let browserName: String
    let traceKind: String
    let url: URL
    let sizeBytes: Int64
    var isSelected: Bool = false
}

// MARK: - Performance Models

nonisolated struct LoginItemEntry: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let program: String
    let scope: String
    let plistURL: URL
    let runAtLoad: Bool
    let keepAlive: Bool
    var isEnabled: Bool
}

struct MaintenanceTaskItem: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let systemImage: String
    let requiresAdmin: Bool
    var lastStatus: String?
    var isRunning: Bool = false
}

// MARK: - Cloud Cleanup Models

nonisolated struct CloudProviderSummary: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let systemImage: String
    let rootURL: URL
    let totalBytes: Int64
    let fileCount: Int
    let largeFiles: [ClutterItem]
    let accentColors: [Color]
}

// MARK: - Persistent App Settings

@Observable
final class AppSettings {
    var moveToTrashByDefault: Bool {
        didSet { UserDefaults.standard.set(moveToTrashByDefault, forKey: "mymaccleaner.moveToTrash") }
    }
    var purgeAgeThresholdDays: Int {
        didSet { UserDefaults.standard.set(purgeAgeThresholdDays, forKey: "mymaccleaner.purgeAgeDays") }
    }
    var largeFileThresholdMB: Int {
        didSet { UserDefaults.standard.set(largeFileThresholdMB, forKey: "mymaccleaner.largeFileMB") }
    }
    var ignoredPaths: [String] {
        didSet { UserDefaults.standard.set(ignoredPaths, forKey: "mymaccleaner.ignoredPaths") }
    }
    var customPurgeRoots: [String] {
        didSet { UserDefaults.standard.set(customPurgeRoots, forKey: "mymaccleaner.customPurgeRoots") }
    }
    var analyticsEnabled: Bool {
        didSet { UserDefaults.standard.set(analyticsEnabled, forKey: "mymaccleaner.analyticsEnabled") }
    }
    var lastSmartCareDate: Date? {
        didSet { UserDefaults.standard.set(lastSmartCareDate, forKey: "mymaccleaner.lastSmartCareDate") }
    }
    var totalReclaimedAllTime: Int64 {
        didSet { UserDefaults.standard.set(Double(totalReclaimedAllTime), forKey: "mymaccleaner.totalReclaimed") }
    }

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "mymaccleaner.moveToTrash") == nil {
            defaults.set(true, forKey: "mymaccleaner.moveToTrash")
        }
        self.moveToTrashByDefault = defaults.bool(forKey: "mymaccleaner.moveToTrash")
        let age = defaults.integer(forKey: "mymaccleaner.purgeAgeDays")
        self.purgeAgeThresholdDays = age > 0 ? age : 7
        let largeMB = defaults.integer(forKey: "mymaccleaner.largeFileMB")
        self.largeFileThresholdMB = largeMB > 0 ? largeMB : 100
        self.ignoredPaths = defaults.stringArray(forKey: "mymaccleaner.ignoredPaths") ?? []
        self.customPurgeRoots = defaults.stringArray(forKey: "mymaccleaner.customPurgeRoots") ?? []
        self.analyticsEnabled = defaults.bool(forKey: "mymaccleaner.analyticsEnabled")
        self.lastSmartCareDate = defaults.object(forKey: "mymaccleaner.lastSmartCareDate") as? Date
        self.totalReclaimedAllTime = Int64(defaults.double(forKey: "mymaccleaner.totalReclaimed"))
    }

    func addIgnoredPath(_ path: String) {
        if !ignoredPaths.contains(path) {
            ignoredPaths.append(path)
        }
    }

    func removeIgnoredPath(_ path: String) {
        ignoredPaths.removeAll { $0 == path }
    }

    func addCustomPurgeRoot(_ path: String) {
        if !customPurgeRoots.contains(path) {
            customPurgeRoots.append(path)
        }
    }

    func removeCustomPurgeRoot(_ path: String) {
        customPurgeRoots.removeAll { $0 == path }
    }
}
