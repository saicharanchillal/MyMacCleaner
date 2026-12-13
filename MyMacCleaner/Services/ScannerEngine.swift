import Foundation
import CryptoKit
import UniformTypeIdentifiers
import SwiftUI
#if os(macOS)
import ImageIO
import CoreGraphics
#endif

nonisolated enum ScannerEngine {
    private static var home: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    // MARK: - 1. Cleanup Categories (System Junk, Dev Tools, AI Tools, Mail, Trash)

    static func scanCleanupCategories(ignoredPaths: [String]) -> [CleanupCategoryResult] {
        var results: [CleanupCategoryResult] = []
        let fm = FileManager.default

        // System Junk
        var sysItems: [CleanItem] = []
        let sysPaths: [(String, String, String, Bool)] = [
            ("User Caches", "Cached app data safe to regenerate", "Library/Caches", true),
            ("User Logs", "Application & system diagnostic logs", "Library/Logs", true),
            ("Saved App States", "Stored window restoration snapshots", "Library/Saved Application State", false),
            ("Crash Reports", "Diagnostic reports from closed apps", "Library/Logs/DiagnosticReports", true),
            ("HTTP Storages", "Cached HTTP networking & HSTS data", "Library/HTTPStorages", false),
            ("WebKit Website Data", "Embedded browser & WebKit caches", "Library/WebKit", false),
            ("Font Caches", "macOS user font registration caches", "Library/Caches/com.apple.ATS", true)
        ]
        for (name, detail, rel, preselected) in sysPaths {
            let url = home.appendingPathComponent(rel)
            guard fm.fileExists(atPath: url.path), !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { continue }
            if rel == "Library/Caches", let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
                let topChildren = children
                    .filter { !SafetyGuard.isIgnored($0, ignoredPaths: ignoredPaths) }
                    .compactMap { child -> CleanItem? in
                        let sz = FileSizer.size(of: child, maxEntries: 12_000)
                        guard sz > 256 * 1024 else { return nil }
                        return CleanItem(
                            name: child.lastPathComponent,
                            detail: "App cache inside ~/Library/Caches",
                            url: child,
                            sizeBytes: sz,
                            modifiedDate: FileSizer.modifiedDate(of: child),
                            group: .systemJunk,
                            isPreselected: preselected
                        )
                    }
                    .sorted { $0.sizeBytes > $1.sizeBytes }
                    .prefix(50)
                sysItems.append(contentsOf: topChildren)
            } else {
                let sz = FileSizer.size(of: url, maxEntries: 15_000)
                guard sz > 64 * 1024 else { continue }
                sysItems.append(CleanItem(
                    name: name,
                    detail: detail,
                    url: url,
                    sizeBytes: sz,
                    modifiedDate: FileSizer.modifiedDate(of: url),
                    group: .systemJunk,
                    isPreselected: preselected
                ))
            }
        }
        // Scan broken / zero-byte or corrupt .plist preference files
        let prefsDir = home.appendingPathComponent("Library/Preferences")
        if let prefs = try? fm.contentsOfDirectory(at: prefsDir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles]) {
            for pref in prefs where pref.pathExtension == "plist" {
                guard !SafetyGuard.isIgnored(pref, ignoredPaths: ignoredPaths) else { continue }
                guard let res = try? pref.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { continue }
                let fileSize = res.fileSize ?? 0
                if fileSize == 0 {
                    sysItems.append(CleanItem(
                        name: pref.lastPathComponent,
                        detail: "Empty preference file (broken plist)",
                        url: pref,
                        sizeBytes: 0,
                        modifiedDate: res.contentModificationDate,
                        group: .systemJunk,
                        isPreselected: false
                    ))
                } else if fileSize < 262_144, let data = try? Data(contentsOf: pref) {
                    if (try? PropertyListSerialization.propertyList(from: data, format: nil)) == nil {
                        sysItems.append(CleanItem(
                            name: pref.lastPathComponent,
                            detail: "Corrupted preference plist (cannot be parsed)",
                            url: pref,
                            sizeBytes: Int64(fileSize),
                            modifiedDate: res.contentModificationDate,
                            group: .systemJunk,
                            isPreselected: false
                        ))
                    }
                }
            }
        }
        results.append(CleanupCategoryResult(kind: .systemJunk, items: sysItems.sorted { $0.sizeBytes > $1.sizeBytes }))

        // Coding & Developer Tool Caches
        let devTargets: [(String, String, String, Bool)] = [
            ("Xcode DerivedData", "Compiled build intermediates & indexes", "Library/Developer/Xcode/DerivedData", true),
            ("Xcode iOS DeviceSupport", "Old iOS symbol files for connected devices", "Library/Developer/Xcode/iOS DeviceSupport", true),
            ("Xcode watchOS DeviceSupport", "Old watchOS symbol files", "Library/Developer/Xcode/watchOS DeviceSupport", true),
            ("Xcode tvOS DeviceSupport", "Old tvOS symbol files", "Library/Developer/Xcode/tvOS DeviceSupport", true),
            ("Xcode visionOS DeviceSupport", "Old visionOS symbol files", "Library/Developer/Xcode/visionOS DeviceSupport", true),
            ("Xcode macOS DeviceSupport", "macOS symbol caches", "Library/Developer/Xcode/macOS DeviceSupport", true),
            ("Xcode Previews Cache", "SwiftUI canvas preview simulator cache", "Library/Developer/Xcode/UserData/Previews", true),
            ("Xcode Documentation Cache", "Cached developer documentation indexes", "Library/Developer/Xcode/DocumentationCache", true),
            ("SwiftPM Cache", "Swift Package Manager cache", "Library/Caches/org.swift.swiftpm", true),
            ("SwiftPM Dot Cache", "SwiftPM ~/.swiftpm cache", ".swiftpm/cache", true),
            ("Xcode App Cache", "Xcode general application cache", "Library/Caches/com.apple.dt.Xcode", true),
            ("Xcode Archives", "Past app archives (.xcarchive)", "Library/Developer/Xcode/Archives", false),
            ("Xcode Module Cache", "Clang & Swift precompiled module caches", "Library/Developer/Xcode/DerivedData/ModuleCache.noindex", true),
            ("Xcode CoreSimulator Caches", "Temporary simulator caches", "Library/Developer/CoreSimulator/Caches", true),
            ("Xcode CoreSimulator Temp", "Simulator temporary files", "Library/Developer/CoreSimulator/Temp", true),
            ("Homebrew Cache", "Downloaded formula & cask bottles", "Library/Caches/Homebrew", true),
            ("npm Cache", "Node Package Manager cache", ".npm", true),
            ("npm Library Cache", "npm cache under ~/Library/Caches", "Library/Caches/npm", true),
            ("node-gyp Cache", "Native Node addon header cache", "Library/Caches/node-gyp", true),
            ("Yarn Cache", "Yarn package cache", "Library/Caches/Yarn", true),
            ("pnpm Store", "pnpm content-addressable store", "Library/pnpm/store", true),
            ("Bun Cache", "Bun installer cache", ".bun/install/cache", true),
            ("Deno Cache", "Deno remote module cache", "Library/Caches/deno", true),
            ("Turbo Cache", "Turborepo local build cache", "Library/Caches/turborepo", true),
            ("Playwright Browsers", "Downloaded Playwright test browser binaries", "Library/Caches/ms-playwright", false),
            ("Cypress Cache", "Downloaded Cypress binary cache", "Library/Caches/Cypress", true),
            ("Puppeteer Cache", "Downloaded Chromium binaries for Puppeteer", ".cache/puppeteer", false),
            ("pip Cache", "Python pip wheel & download cache", "Library/Caches/pip", true),
            ("uv Cache", "uv Python package cache", ".cache/uv", true),
            ("Poetry Cache", "Python Poetry cache", "Library/Caches/pypoetry", true),
            ("Conda Package Cache", "Conda/Miniforge downloaded package tarballs", ".conda/pkgs", true),
            ("Ruff Cache", "Ruff linter/formatter cache", ".cache/ruff", true),
            ("mypy Cache", "mypy static type checker cache", ".cache/mypy", true),
            ("Cargo Registry Cache", "Rust crate registry archive cache", ".cargo/registry/cache", true),
            ("Cargo Git Cache", "Rust git dependency checkouts", ".cargo/git/db", true),
            ("Rustup Downloads", "Temporary Rust toolchain downloads", ".rustup/downloads", true),
            ("Go Build Cache", "Go compiled package cache", "Library/Caches/go-build", true),
            ("CocoaPods Cache", "CocoaPods podspecs & tarballs", "Library/Caches/CocoaPods", true),
            ("Carthage Cache", "Carthage built dependency cache", "Library/Caches/org.carthage.CarthageKit", true),
            ("Gradle Cache", "Gradle build cache", ".gradle/caches", true),
            ("Maven Repository", "Maven local dependency cache", ".m2/repository", false),
            ("Android Build Cache", "Android Studio & SDK temp cache", ".android/cache", true),
            ("Bundler / Gem Cache", "Ruby Gem cached downloads", ".gem/specs", true),
            ("Composer Cache", "PHP Composer package cache", "Library/Caches/composer", true),
            ("Dart / Flutter Pub Cache", "Pub package download cache", ".pub-cache", false),
            ("NuGet Package Cache", ".NET NuGet package cache", ".nuget/packages", false),
            ("Docker Data", "Docker Desktop container disk images", "Library/Containers/com.docker.docker/Data/vms", false),
            ("VS Code CachedData", "Visual Studio Code cached extensions & data", "Library/Application Support/Code/CachedData", true),
            ("VS Code Cached VSIXs", "Downloaded extension installer packages", "Library/Application Support/Code/CachedExtensionVSIXs", true),
            ("VS Code Logs", "Visual Studio Code diagnostic logs", "Library/Application Support/Code/logs", true),
            ("JetBrains Caches", "IntelliJ, WebStorm, PyCharm caches", "Library/Caches/JetBrains", true),
            ("Zed Editor Logs", "Zed editor diagnostic logs", "Library/Logs/Zed", true),
            ("mise Cache", "mise tool version manager cache", "Library/Caches/mise", true),
            ("rbenv Cache", "Ruby build cached downloads", ".rbenv/cache", true),
            ("pyenv Cache", "Python build cached downloads", ".pyenv/cache", true)
        ]
        var devItems: [CleanItem] = []
        for (name, detail, rel, preselected) in devTargets {
            let url = home.appendingPathComponent(rel)
            guard fm.fileExists(atPath: url.path), !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { continue }
            // Never queue the running app's own DerivedData subfolder for deletion
            if rel == "Library/Developer/Xcode/DerivedData" && SafetyGuard.containsRunningApp(url) {
                if let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
                    for child in children {
                        guard !SafetyGuard.containsRunningApp(child),
                              !SafetyGuard.isIgnored(child, ignoredPaths: ignoredPaths) else { continue }
                        let sz = FileSizer.size(of: child, maxEntries: 20_000)
                        guard sz > 128 * 1024 else { continue }
                        devItems.append(CleanItem(
                            name: "DerivedData: \(child.lastPathComponent)",
                            detail: detail,
                            url: child,
                            sizeBytes: sz,
                            modifiedDate: FileSizer.modifiedDate(of: child),
                            group: .devTools,
                            isPreselected: preselected
                        ))
                    }
                }
                continue
            }
            guard !SafetyGuard.containsRunningApp(url) else { continue }
            let sz = FileSizer.size(of: url, maxEntries: 25_000)
            guard sz > 128 * 1024 else { continue }
            devItems.append(CleanItem(
                name: name,
                detail: detail,
                url: url,
                sizeBytes: sz,
                modifiedDate: FileSizer.modifiedDate(of: url),
                group: .devTools,
                isPreselected: preselected
            ))
        }
        results.append(CleanupCategoryResult(kind: .devTools, items: devItems.sorted { $0.sizeBytes > $1.sizeBytes }))

        // Terminal & Shell Junk
        var termItems: [CleanItem] = []
        let terminalTargets: [(String, String, String, Bool)] = [
            ("Homebrew Logs", "Past brew install & update logs", "Library/Logs/Homebrew", true),
            ("npm Debug Logs", "Saved npm error & debug logs", ".npm/_logs", true),
            ("Yarn Berry Cache", "Yarn v2/v3/v4 global cache", ".yarn/berry/cache", true),
            ("nvm Download Cache", "Downloaded Node.js installer tarballs", ".nvm/.cache", true),
            ("Kubernetes Cache", "kubectl API discovery & HTTP cache", ".kube/cache", true),
            ("Terraform Plugin Cache", "Cached Terraform provider binaries", ".terraform.d/plugin-cache", false),
            ("Helm Cache", "Helm chart repository cache", "Library/Caches/helm", true),
            ("GitHub CLI Cache", "gh CLI response cache", ".cache/gh", true),
            ("zsh Saved Sessions", "Old Terminal zsh session restore files", ".zsh_sessions", false),
            ("bash Saved Sessions", "Old Terminal bash session restore files", ".bash_sessions", false),
            ("less History", "Saved pager search history file", ".lesshst", false),
            ("XDG CLI Cache (pre-commit)", "pre-commit hook virtualenvs & cache", ".cache/pre-commit", false),
            ("XDG CLI Cache (fontconfig)", "Fontconfig CLI cache files", ".cache/fontconfig", true),
            ("XDG CLI Cache (typescript)", "TypeScript CLI language cache", ".cache/typescript", true),
            ("XDG CLI Cache (node)", "Node.js CLI Corepack/cache", ".cache/node", true),
            ("XDG CLI Cache (pip)", "pip CLI wheel cache under ~/.cache", ".cache/pip", true)
        ]
        for (name, detail, rel, preselected) in terminalTargets {
            let url = home.appendingPathComponent(rel)
            guard fm.fileExists(atPath: url.path), !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { continue }
            let sz = FileSizer.size(of: url, maxEntries: 15_000)
            guard sz > 8 * 1024 else { continue }
            termItems.append(CleanItem(
                name: name,
                detail: detail,
                url: url,
                sizeBytes: sz,
                modifiedDate: FileSizer.modifiedDate(of: url),
                group: .terminalJunk,
                isPreselected: preselected
            ))
        }
        // Detect ~/.zcompdump* shell completion caches
        if let homeEntries = try? fm.contentsOfDirectory(at: home, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for entry in homeEntries where entry.lastPathComponent.hasPrefix(".zcompdump") {
                guard !SafetyGuard.isIgnored(entry, ignoredPaths: ignoredPaths) else { continue }
                let sz = FileSizer.size(of: entry, maxEntries: 10)
                if sz > 1024 {
                    termItems.append(CleanItem(
                        name: entry.lastPathComponent,
                        detail: "zsh completion dump cache (auto-regenerates)",
                        url: entry,
                        sizeBytes: sz,
                        modifiedDate: FileSizer.modifiedDate(of: entry),
                        group: .terminalJunk,
                        isPreselected: true
                    ))
                }
            }
        }
        // Auto-discover remaining ~/.cache subfolders not already covered
        let skipCacheDirs: Set<String> = ["huggingface", "lm-studio", "uv", "pre-commit", "fontconfig", "typescript", "node", "pip", "puppeteer", "ruff", "mypy", "gh"]
        let xdgCache = home.appendingPathComponent(".cache")
        if let cacheSubs = try? fm.contentsOfDirectory(at: xdgCache, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            for sub in cacheSubs where !skipCacheDirs.contains(sub.lastPathComponent) {
                guard !SafetyGuard.isIgnored(sub, ignoredPaths: ignoredPaths) else { continue }
                let sz = FileSizer.size(of: sub, maxEntries: 12_000)
                guard sz > 256 * 1024 else { continue }
                termItems.append(CleanItem(
                    name: "~/.cache/\(sub.lastPathComponent)",
                    detail: "CLI tool cache in ~/.cache",
                    url: sub,
                    sizeBytes: sz,
                    modifiedDate: FileSizer.modifiedDate(of: sub),
                    group: .terminalJunk,
                    isPreselected: false
                ))
            }
        }
        // Scan ~/.local/state subfolders (CLI logs & state)
        let localState = home.appendingPathComponent(".local/state")
        if let stateSubs = try? fm.contentsOfDirectory(at: localState, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            for sub in stateSubs {
                guard !SafetyGuard.isIgnored(sub, ignoredPaths: ignoredPaths) else { continue }
                let sz = FileSizer.size(of: sub, maxEntries: 8_000)
                guard sz > 256 * 1024 else { continue }
                termItems.append(CleanItem(
                    name: "~/.local/state/\(sub.lastPathComponent)",
                    detail: "CLI runtime log or state directory",
                    url: sub,
                    sizeBytes: sz,
                    modifiedDate: FileSizer.modifiedDate(of: sub),
                    group: .terminalJunk,
                    isPreselected: false
                ))
            }
        }
        results.append(CleanupCategoryResult(kind: .terminalJunk, items: termItems.sorted { $0.sizeBytes > $1.sizeBytes }))

        // AI Tool Artifacts
        let aiTargets: [(String, String, String, Bool)] = [
            ("Claude Cache", "Claude Desktop cache & temporary assets", "Library/Application Support/Claude/Cache", true),
            ("Claude Logs", "Claude Desktop diagnostic logs", "Library/Logs/Claude", true),
            ("Cursor Cache", "Cursor editor cached data", "Library/Application Support/Cursor/CachedData", true),
            ("Windsurf Cache", "Windsurf editor cached data", "Library/Application Support/Windsurf/CachedData", true),
            ("HuggingFace Hub Cache", "Downloaded transformers & model blobs", ".cache/huggingface", false),
            ("Ollama Models", "Local LLM weights managed by Ollama", ".ollama/models", false),
            ("LM Studio Models", "Local model downloads from LM Studio", ".cache/lm-studio", false),
            ("Copilot Cache", "GitHub Copilot local index cache", ".config/github-copilot", true),
            ("Codex Cache", "OpenAI Codex local cache", ".codex", false)
        ]
        var aiItems: [CleanItem] = []
        for (name, detail, rel, preselected) in aiTargets {
            let url = home.appendingPathComponent(rel)
            guard fm.fileExists(atPath: url.path), !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { continue }
            let sz = FileSizer.size(of: url, maxEntries: 20_000)
            guard sz > 64 * 1024 else { continue }
            aiItems.append(CleanItem(
                name: name,
                detail: detail,
                url: url,
                sizeBytes: sz,
                modifiedDate: FileSizer.modifiedDate(of: url),
                group: .aiJunk,
                isPreselected: preselected
            ))
        }
        results.append(CleanupCategoryResult(kind: .aiJunk, items: aiItems.sorted { $0.sizeBytes > $1.sizeBytes }))

        // Mail Attachments
        var mailItems: [CleanItem] = []
        let mailDownloads = home.appendingPathComponent("Library/Mail")
        if fm.fileExists(atPath: mailDownloads.path), !SafetyGuard.isIgnored(mailDownloads, ignoredPaths: ignoredPaths) {
            if let enumerator = fm.enumerator(at: mailDownloads, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
                var scanned = 0
                for case let url as URL in enumerator {
                    scanned += 1
                    if scanned > 4000 { break }
                    if url.lastPathComponent == "Attachments" {
                        let sz = FileSizer.size(of: url, maxEntries: 8000)
                        if sz > 64 * 1024 {
                            mailItems.append(CleanItem(
                                name: "Mail Attachments (\(url.deletingLastPathComponent().lastPathComponent))",
                                detail: "Locally cached email attachment downloads",
                                url: url,
                                sizeBytes: sz,
                                modifiedDate: FileSizer.modifiedDate(of: url),
                                group: .mailAttachments,
                                isPreselected: false
                            ))
                        }
                        enumerator.skipDescendants()
                    }
                }
            }
        }
        results.append(CleanupCategoryResult(kind: .mailAttachments, items: mailItems.sorted { $0.sizeBytes > $1.sizeBytes }))

        // Trash Bins
        var trashItems: [CleanItem] = []
        let trashURL = home.appendingPathComponent(".Trash")
        if let contents = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for entry in contents where !SafetyGuard.isIgnored(entry, ignoredPaths: ignoredPaths) {
                let sz = FileSizer.size(of: entry, maxEntries: 10_000)
                trashItems.append(CleanItem(
                    name: entry.lastPathComponent,
                    detail: "Item waiting in macOS Trash",
                    url: entry,
                    sizeBytes: sz,
                    modifiedDate: FileSizer.modifiedDate(of: entry),
                    group: .trashBins,
                    isPreselected: true
                ))
            }
        }
        results.append(CleanupCategoryResult(kind: .trashBins, items: trashItems.sorted { $0.sizeBytes > $1.sizeBytes }))

        return results
    }

    // MARK: - 2. Project Artifact Purge

    private static let artifactNames: Set<String> = [
        "node_modules", ".next", ".turbo", "target", ".build",
        ".venv", "venv", "__pycache__", "Pods", "DerivedData", "vendor",
        ".gradle", "dist"
    ]

    static func defaultPurgeRoots(customRoots: [String]) -> [URL] {
        let names = ["Projects", "Code", "dev", "GitHub", "Workspace", "Developer", "repos"]
        var urls = names.map { home.appendingPathComponent($0) }
        urls.append(contentsOf: customRoots.map { URL(fileURLWithPath: $0) })
        var seen = Set<String>()
        return urls.filter { url in
            let path = url.standardizedFileURL.path
            guard FileManager.default.fileExists(atPath: path), !seen.contains(path) else { return false }
            seen.insert(path)
            return true
        }
    }

    static func scanPurgeProjects(roots: [URL], ageThresholdDays: Int, ignoredPaths: [String]) -> [PurgeArtifact] {
        let fm = FileManager.default
        var found: [PurgeArtifact] = []
        var visited = 0

        for root in roots {
            guard fm.fileExists(atPath: root.path), !SafetyGuard.isIgnored(root, ignoredPaths: ignoredPaths) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
                options: [.skipsPackageDescendants]
            ) else { continue }

            for case let url as URL in enumerator {
                visited += 1
                if visited > 35_000 { break }
                if SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) {
                    enumerator.skipDescendants()
                    continue
                }
                let name = url.lastPathComponent
                if name == ".git" {
                    enumerator.skipDescendants()
                    continue
                }

                let depth = url.pathComponents.count - root.pathComponents.count
                if depth > 5 {
                    enumerator.skipDescendants()
                    continue
                }

                let isCMakeBuild = name.hasPrefix("cmake-build-")
                guard artifactNames.contains(name) || isCMakeBuild else { continue }
                guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]),
                      values.isDirectory == true,
                      values.isSymbolicLink != true else { continue }

                enumerator.skipDescendants()
                let sz = FileSizer.size(of: url, maxEntries: 25_000)
                guard sz > 512 * 1024 else { continue }
                let projectURL = url.deletingLastPathComponent()
                let modified = values.contentModificationDate ?? Date()

                found.append(PurgeArtifact(
                    projectName: projectURL.lastPathComponent,
                    projectURL: projectURL,
                    artifactName: name,
                    artifactURL: url,
                    sizeBytes: sz,
                    lastModified: modified,
                    ageThresholdDays: ageThresholdDays
                ))
            }
        }
        return found.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    // MARK: - 3. Applications (Uninstaller, Leftovers, Homebrew Updater)

    static func scanInstalledApps(ignoredPaths: [String]) -> [InstalledApp] {
        let fm = FileManager.default
        let appDirs = [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications")
        ]
        var discovered: [(url: URL, bundle: Bundle?, name: String, bundleID: String?, version: String)] = []
        var seenPaths = Set<String>()

        for dir in appDirs {
            guard let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for item in contents where item.pathExtension == "app" {
                guard fm.fileExists(atPath: item.path),
                      !seenPaths.contains(item.path),
                      !SafetyGuard.isIgnored(item, ignoredPaths: ignoredPaths) else { continue }
                seenPaths.insert(item.path)

                let bundle = Bundle(url: item)
                let plistName = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? item.deletingPathExtension().lastPathComponent
                let bundleID = bundle?.bundleIdentifier
                let version = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                    ?? bundle?.object(forInfoDictionaryKey: "CFBundleVersion") as? String
                    ?? "—"
                discovered.append((item, bundle, plistName, bundleID, version))
            }
        }

        let allBundleIDs = Set(discovered.compactMap { $0.bundleID?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        var apps: [InstalledApp] = []
        for entry in discovered {
            let size = FileSizer.size(of: entry.url, maxEntries: 15_000)
            let lastUsed = FileSizer.lastUsedDate(of: entry.url)
            let arch = detectArchitecture(for: entry.bundle)
            let associated = findAssociatedFiles(
                for: entry.name,
                bundleID: entry.bundleID,
                appURL: entry.url,
                executableName: entry.bundle?.executableURL?.lastPathComponent,
                allBundleIDs: allBundleIDs
            )

            apps.append(InstalledApp(
                id: entry.url.path,
                name: entry.name,
                bundleIdentifier: entry.bundleID,
                version: entry.version,
                url: entry.url,
                appSizeBytes: size,
                lastUsedDate: lastUsed,
                architecture: arch,
                isRunning: false,
                associatedFiles: associated
            ))
        }
        return apps.sorted { $0.appSizeBytes > $1.appSizeBytes }
    }

    private static func detectArchitecture(for bundle: Bundle?) -> String {
        guard let execURL = bundle?.executableURL,
              let handle = try? FileHandle(forReadingFrom: execURL),
              let header = try? handle.read(upToCount: 8),
              header.count >= 8 else { return "Native" }
        try? handle.close()

        let magic = header.subdata(in: 0..<4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        switch magic {
        case 0xBEBAFECA, 0xCAFEBABE:
            return "Universal"
        case 0xFEEDFACF:
            // Little-endian 64-bit Mach-O — inspect cputype field
            let cpuType = header.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            if cpuType == 0x0100000C { return "Apple Silicon" }
            if cpuType == 0x01000007 { return "Intel" }
            return "64-bit"
        case 0xCFFAEDFE:
            let cpuType = header.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).bigEndian }
            if cpuType == 0x0100000C { return "Apple Silicon" }
            if cpuType == 0x01000007 { return "Intel" }
            return "64-bit"
        case 0xCEFAEDFE, 0xFEEDFACE:
            return "Intel (32-bit)"
        default:
            return "Native"
        }
    }

    /// Deep macOS file discovery across 33+ user, system, container, helper, receipt, and CLI locations
    /// so uninstalling an app can remove every associated file.
    private static func findAssociatedFiles(
        for appName: String,
        bundleID: String?,
        appURL: URL,
        executableName: String?,
        allBundleIDs: Set<String>
    ) -> [AppAssociatedFile] {
        let fm = FileManager.default
        let appBaseName = appURL.deletingPathExtension().lastPathComponent

        let userLocations: [(String, String)] = [
            ("Application Support", "Library/Application Support"),
            ("Caches", "Library/Caches"),
            ("Logs", "Library/Logs"),
            ("Diagnostic Reports", "Library/Logs/DiagnosticReports"),
            ("Crash Reporter", "Library/Application Support/CrashReporter"),
            ("Preferences", "Library/Preferences"),
            ("Preferences (ByHost)", "Library/Preferences/ByHost"),
            ("Saved State", "Library/Saved Application State"),
            ("Containers", "Library/Containers"),
            ("Group Containers", "Library/Group Containers"),
            ("Application Scripts", "Library/Application Scripts"),
            ("HTTP Storages", "Library/HTTPStorages"),
            ("WebKit Data", "Library/WebKit"),
            ("Cookies", "Library/Cookies"),
            ("Launch Agents", "Library/LaunchAgents"),
            ("Internet Plug-Ins", "Library/Internet Plug-Ins"),
            ("Services", "Library/Services"),
            ("QuickLook Plugins", "Library/QuickLook"),
            ("Spotlight Plugins", "Library/Spotlight"),
            ("CoreSpotlight Metadata", "Library/Metadata/CoreSpotlight"),
            ("Preference Panes", "Library/PreferencePanes"),
            ("Color Pickers", "Library/ColorPickers"),
            ("CLI Config", ".config"),
            ("CLI Data", ".local/share"),
            ("CLI Cache", ".cache")
        ]

        let systemLocations: [(String, String)] = [
            ("System Application Support", "/Library/Application Support"),
            ("System Caches", "/Library/Caches"),
            ("System Logs", "/Library/Logs"),
            ("System Preferences", "/Library/Preferences"),
            ("System Launch Agents", "/Library/LaunchAgents"),
            ("System Launch Daemons", "/Library/LaunchDaemons"),
            ("Privileged Helper Tools", "/Library/PrivilegedHelperTools"),
            ("System Extensions", "/Library/SystemExtensions"),
            ("Kernel Extensions", "/Library/Extensions"),
            ("Install Receipts", "/private/var/db/receipts")
        ]

        var matches: [AppAssociatedFile] = []
        var seen = Set<String>()

        let rawNames = [appName, appBaseName, executableName ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 }
        let nameTokens = Set(rawNames.map { $0.lowercased() })
        let compactNameTokens = Set(nameTokens.map { $0.replacingOccurrences(of: " ", with: "") }.filter { $0.count >= 4 })

        let normalizedBundleID = bundleID?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let isAppleBundle = normalizedBundleID?.hasPrefix("com.apple.") ?? false

        func entryMatches(_ entryName: String) -> Bool {
            let lower = entryName.lowercased()
            // Avoid accidentally matching unrelated Apple system files
            if !isAppleBundle && lower.hasPrefix("com.apple.") {
                return false
            }

            let stripped = lower
                .replacingOccurrences(of: ".plist", with: "")
                .replacingOccurrences(of: ".savedstate", with: "")
                .replacingOccurrences(of: ".bom", with: "")
                .replacingOccurrences(of: ".binarycookies", with: "")
                .replacingOccurrences(of: ".sfl2", with: "")
                .replacingOccurrences(of: ".sfl3", with: "")
                .replacingOccurrences(of: ".sfl4", with: "")

            if let bid = normalizedBundleID, bid.count >= 5 {
                if lower == bid || stripped == bid || lower.hasPrefix(bid + ".") || lower.hasPrefix(bid + "-") || lower.hasPrefix(bid + "_") {
                    return true
                }
                // Match Group Containers like "TEAMID.com.vendor.app"
                if lower.contains("." + bid) || lower.hasSuffix(bid) {
                    return true
                }
                // Match ByHost prefs like "com.vendor.app.UUID.plist"
                if stripped.hasPrefix(bid + ".") {
                    return true
                }
                // Match privileged helpers / launch daemons like "com.vendor.app.helper"
                // Guard against cross-matching sibling or parent apps (e.g. com.google.drivefs.shortcuts.slides -> com.google.drivefs)
                let parts = bid.split(separator: ".")
                let genericSubappTokens: Set<Substring> = ["shortcuts", "apps", "web", "webapp", "launcher", "helper", "agent", "tools", "suite"]
                if parts.count >= 3 {
                    let base = parts.prefix(3).joined(separator: ".")
                    let isSubappOfAnother = parts.count > 3 && (
                        genericSubappTokens.contains(parts[3]) ||
                        allBundleIDs.contains { $0 != bid && ($0 == base || $0.hasPrefix(base + ".")) }
                    )
                    if !isSubappOfAnother && base.count >= 8 && (lower.hasPrefix(base + ".") || stripped == base) {
                        return true
                    }
                }
            }

            for token in nameTokens where token.count >= 4 {
                if lower == token || stripped == token || lower == "\(token).app" {
                    return true
                }
                if lower.hasPrefix(token + "_") || lower.hasPrefix(token + "-") || lower.hasPrefix(token + " ") {
                    return true
                }
            }

            for compact in compactNameTokens where compact.count >= 5 {
                let entryCompact = stripped.replacingOccurrences(of: " ", with: "")
                if entryCompact == compact {
                    return true
                }
            }
            return false
        }

        func scanDirectory(label: String, dir: URL, requiresAdmin: Bool, checkVendorSubfolders: Bool) {
            guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
                return
            }
            for entry in entries {
                let name = entry.lastPathComponent
                if name == ".DS_Store" || name == ".localized" { continue }
                if entryMatches(name) {
                    guard !seen.contains(entry.path) else { continue }
                    seen.insert(entry.path)
                    let sz = FileSizer.size(of: entry, maxEntries: 8_000)
                    matches.append(AppAssociatedFile(
                        kindLabel: label,
                        url: entry,
                        sizeBytes: sz,
                        requiresAdmin: requiresAdmin,
                        isSelected: !requiresAdmin
                    ))
                } else if checkVendorSubfolders,
                          (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                          let subEntries = try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                    // Check vendor folders (e.g. ~/Library/Application Support/Google/Chrome)
                    for sub in subEntries where entryMatches(sub.lastPathComponent) {
                        guard !seen.contains(sub.path) else { continue }
                        seen.insert(sub.path)
                        let sz = FileSizer.size(of: sub, maxEntries: 8_000)
                        matches.append(AppAssociatedFile(
                            kindLabel: label,
                            url: sub,
                            sizeBytes: sz,
                            requiresAdmin: requiresAdmin,
                            isSelected: !requiresAdmin
                        ))
                    }
                }
            }
        }

        for (label, rel) in userLocations {
            let dir = home.appendingPathComponent(rel)
            let checkNested = (rel == "Library/Application Support" || rel == "Library/Caches")
            scanDirectory(label: label, dir: dir, requiresAdmin: false, checkVendorSubfolders: checkNested)
        }

        for (label, absPath) in systemLocations {
            let dir = URL(fileURLWithPath: absPath)
            let needsAdmin = (absPath == "/private/var/db/receipts" || !fm.isWritableFile(atPath: absPath))
            let checkNested = (absPath == "/Library/Application Support")
            scanDirectory(label: label, dir: dir, requiresAdmin: needsAdmin, checkVendorSubfolders: checkNested)
        }

        return matches.sorted {
            if $0.requiresAdmin != $1.requiresAdmin { return !$0.requiresAdmin }
            return $0.sizeBytes > $1.sizeBytes
        }
    }

    static func scanAppLeftovers(installedApps: [InstalledApp], ignoredPaths: [String]) -> [AppLeftover] {
        let fm = FileManager.default
        let installedBundleIDs = Set(installedApps.compactMap { $0.bundleIdentifier?.lowercased() })
        let installedNames = Set(installedApps.map { $0.name.lowercased() })
        let safeVendorPrefixes = ["com.apple.", "apple", "com.microsoft.", "group.com.apple", "system", "mobilesync", "icloud", "cloudkit", "knowledge", "core"]

        let dirs: [(String, String)] = [
            ("Application Support", "Library/Application Support"),
            ("Caches", "Library/Caches"),
            ("Preferences", "Library/Preferences"),
            ("Saved State", "Library/Saved Application State"),
            ("Containers", "Library/Containers"),
            ("Group Containers", "Library/Group Containers"),
            ("HTTP Storages", "Library/HTTPStorages"),
            ("WebKit", "Library/WebKit"),
            ("Logs", "Library/Logs"),
            ("Application Scripts", "Library/Application Scripts")
        ]

        var leftovers: [AppLeftover] = []
        var seen = Set<String>()
        for (source, rel) in dirs {
            let root = home.appendingPathComponent(rel)
            guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { continue }
            for entry in entries where !SafetyGuard.isIgnored(entry, ignoredPaths: ignoredPaths) && !seen.contains(entry.path) {
                let rawName = entry.lastPathComponent
                let lower = rawName.lowercased()
                if safeVendorPrefixes.contains(where: { lower.hasPrefix($0) }) { continue }
                let stripped = lower
                    .replacingOccurrences(of: ".plist", with: "")
                    .replacingOccurrences(of: ".savedstate", with: "")
                let looksReverseDNS = stripped.contains(".") && stripped.split(separator: ".").count >= 3
                guard looksReverseDNS else { continue }
                let matchesInstalled = installedBundleIDs.contains { stripped.hasPrefix($0) || $0.hasPrefix(stripped) || stripped.contains(".\($0)") }
                    || installedNames.contains { $0.count >= 4 && stripped.contains($0.replacingOccurrences(of: " ", with: "")) }
                if !matchesInstalled {
                    let sz = FileSizer.size(of: entry, maxEntries: 5000)
                    guard sz > 16 * 1024 else { continue }
                    seen.insert(entry.path)
                    leftovers.append(AppLeftover(
                        name: rawName,
                        sourceLabel: source,
                        url: entry,
                        sizeBytes: sz,
                        modifiedDate: FileSizer.modifiedDate(of: entry)
                    ))
                }
            }
        }
        return leftovers.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(100).map { $0 }
    }

    static func checkHomebrewUpdates() -> (brewInstalled: Bool, updates: [HomebrewUpdateItem]) {
        guard let brewPath = ShellRunner.findExecutable(named: "brew") else {
            return (false, [])
        }
        let result = ShellRunner.run(brewPath, arguments: ["outdated", "--json=v2"], timeout: 18)
        guard result.exitCode == 0, let data = result.output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (true, [])
        }
        var items: [HomebrewUpdateItem] = []
        if let casks = json["casks"] as? [[String: Any]] {
            for c in casks {
                let name = c["name"] as? String ?? "Unknown"
                let installed = (c["installed_versions"] as? [String])?.first ?? "—"
                let current = c["current_version"] as? String ?? "—"
                items.append(HomebrewUpdateItem(id: "cask:\(name)", name: name, installedVersion: installed, currentVersion: current, isCask: true))
            }
        }
        if let formulae = json["formulae"] as? [[String: Any]] {
            for f in formulae {
                let name = f["name"] as? String ?? "Unknown"
                let installed = (f["installed_versions"] as? [String])?.first ?? "—"
                let current = f["current_version"] as? String ?? "—"
                items.append(HomebrewUpdateItem(id: "formula:\(name)", name: name, installedVersion: installed, currentVersion: current, isCask: false))
            }
        }
        return (true, items)
    }

    // MARK: - 4. My Clutter (Large & Old, Downloads, AI Clutter, SHA-256 Duplicates, Similar Images)

    static func scanLargeAndOld(roots: [URL], thresholdMB: Int, ignoredPaths: [String]) -> [ClutterItem] {
        let minBytes = Int64(max(10, thresholdMB)) * 1_048_576
        let fm = FileManager.default
        var results: [ClutterItem] = []

        for root in roots {
            guard fm.fileExists(atPath: root.path), !SafetyGuard.isIgnored(root, ignoredPaths: ignoredPaths) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey, .contentTypeKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            var scanned = 0
            for case let url as URL in enumerator {
                scanned += 1
                if scanned > 25_000 { break }
                guard !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else {
                    enumerator.skipDescendants()
                    continue
                }
                guard let res = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey, .contentTypeKey]),
                      res.isRegularFile == true else { continue }
                let size = Int64(res.totalFileAllocatedSize ?? res.fileSize ?? 0)
                guard size >= minBytes else { continue }
                let kind = res.contentType?.localizedDescription ?? url.pathExtension.uppercased()
                results.append(ClutterItem(
                    name: url.lastPathComponent,
                    url: url,
                    sizeBytes: size,
                    modifiedDate: res.contentModificationDate,
                    fileKind: kind.isEmpty ? "File" : kind,
                    category: .largeAndOld
                ))
            }
        }
        return results.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(120).map { $0 }
    }

    static func scanDownloads(ignoredPaths: [String]) -> [ClutterItem] {
        let fm = FileManager.default
        let downloads = home.appendingPathComponent("Downloads")
        guard let entries = try? fm.contentsOfDirectory(
            at: downloads,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey, .totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let installerExts: Set<String> = ["dmg", "pkg", "iso", "zip", "tar", "gz", "xz", "7z", "rar"]
        return entries.compactMap { url -> ClutterItem? in
            guard !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { return nil }
            let sz = FileSizer.size(of: url, maxEntries: 5000)
            guard sz > 100 * 1024 else { return nil }
            let ext = url.pathExtension.lowercased()
            let label = installerExts.contains(ext) ? "Installer / Archive" : (ext.isEmpty ? "Item" : ext.uppercased())
            return ClutterItem(
                name: url.lastPathComponent,
                url: url,
                sizeBytes: sz,
                modifiedDate: FileSizer.modifiedDate(of: url),
                fileKind: label,
                category: .downloads,
                isSelected: installerExts.contains(ext)
            )
        }
        .sorted { $0.sizeBytes > $1.sizeBytes }
    }

    static func scanDuplicates(roots: [URL], ignoredPaths: [String]) -> [DuplicateGroup] {
        let fm = FileManager.default
        var bySize: [Int64: [URL]] = [:]

        for root in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            var scanned = 0
            for case let url as URL in enumerator {
                scanned += 1
                if scanned > 60_000 { break }
                // Never inspect inside Apple Photos library packages directly
                if url.path.lowercased().contains(".photoslibrary") {
                    enumerator.skipDescendants()
                    continue
                }
                guard !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { continue }
                guard let res = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      res.isRegularFile == true,
                      let sz = res.fileSize, sz >= 32 * 1024 else { continue }
                bySize[Int64(sz), default: []].append(url)
            }
        }

        var groups: [DuplicateGroup] = []
        for (size, urls) in bySize where urls.count >= 2 {
            var byQuickHash: [String: [URL]] = [:]
            for url in urls {
                guard let qHash = quickSHA256(of: url) else { continue }
                byQuickHash[qHash, default: []].append(url)
            }

            for (_, candidateURLs) in byQuickHash where candidateURLs.count >= 2 {
                var byFullHash: [String: [URL]] = [:]
                for url in candidateURLs {
                    guard let fHash = (size <= 2 * 1024 * 1024 ? quickSHA256(of: url) : fullSHA256(of: url)) else { continue }
                    byFullHash[fHash, default: []].append(url)
                }

                for (hash, dupURLs) in byFullHash where dupURLs.count >= 2 {
                    let sorted = dupURLs.sorted {
                        (FileSizer.modifiedDate(of: $0) ?? .distantPast) < (FileSizer.modifiedDate(of: $1) ?? .distantPast)
                    }
                    let items = sorted.enumerated().map { idx, url in
                        ClutterItem(
                            name: url.lastPathComponent,
                            url: url,
                            sizeBytes: size,
                            modifiedDate: FileSizer.modifiedDate(of: url),
                            fileKind: url.pathExtension.uppercased(),
                            category: .duplicates,
                            isSelected: idx > 0 // Keep oldest/original unselected
                        )
                    }
                    groups.append(DuplicateGroup(id: hash, fileSize: size, items: items))
                }
            }
        }
        return groups.sorted { $0.fileSize * Int64($0.items.count - 1) > $1.fileSize * Int64($1.items.count - 1) }.prefix(100).map { $0 }
    }

    private static func fullSHA256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        let chunkSize = 1024 * 1024
        while let data = try? handle.read(upToCount: chunkSize), !data.isEmpty {
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func quickSHA256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        let head = (try? handle.read(upToCount: 1024 * 1024)) ?? Data()
        hasher.update(data: head)
        let size = (try? handle.seekToEnd()) ?? 0
        if size > 1024 * 1024 {
            try? handle.seek(toOffset: size - min(size, 256 * 1024))
            let tail = (try? handle.read(upToCount: 256 * 1024)) ?? Data()
            hasher.update(data: tail)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func scanSimilarImages(roots: [URL], ignoredPaths: [String]) -> [SimilarImageGroup] {
        #if os(macOS)
        let fm = FileManager.default
        let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic", "webp", "tiff"]
        var hashed: [(url: URL, hash: UInt64, size: Int64)] = []

        for root in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            var scanned = 0
            for case let url as URL in enumerator {
                scanned += 1
                if scanned > 6000 || hashed.count > 400 { break }
                guard !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else { continue }
                guard imageExts.contains(url.pathExtension.lowercased()),
                      let res = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      res.isRegularFile == true,
                      let sz = res.fileSize, sz > 40 * 1024 else { continue }
                if let hash = averageImageHash(of: url) {
                    hashed.append((url, hash, Int64(sz)))
                }
            }
        }

        var used = Set<Int>()
        var groups: [SimilarImageGroup] = []
        for i in 0..<hashed.count {
            if used.contains(i) { continue }
            var cluster = [hashed[i]]
            used.insert(i)
            for j in (i + 1)..<hashed.count {
                if used.contains(j) { continue }
                if (hashed[i].hash ^ hashed[j].hash).nonzeroBitCount <= 6 {
                    cluster.append(hashed[j])
                    used.insert(j)
                }
            }
            if cluster.count >= 2 {
                let items = cluster.enumerated().map { idx, entry in
                    ClutterItem(
                        name: entry.url.lastPathComponent,
                        url: entry.url,
                        sizeBytes: entry.size,
                        modifiedDate: FileSizer.modifiedDate(of: entry.url),
                        fileKind: entry.url.pathExtension.uppercased(),
                        category: .similarImages,
                        isSelected: idx > 0
                    )
                }
                groups.append(SimilarImageGroup(id: cluster[0].url.path, items: items))
            }
        }
        return groups.prefix(25).map { $0 }
        #else
        return []
        #endif
    }

    #if os(macOS)
    private static func averageImageHash(of url: URL) -> UInt64? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: 32,
            kCGImageSourceCreateThumbnailFromImageAlways: true
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
        var pixels = [UInt8](repeating: 0, count: 64)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: &pixels, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 8, space: colorSpace, bitmapInfo: 0) else {
            return nil
        }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        let avg = pixels.reduce(0) { $0 + Int($1) } / 64
        var hash: UInt64 = 0
        for (i, p) in pixels.enumerated() where Int(p) >= avg {
            hash |= (UInt64(1) << UInt64(i))
        }
        return hash
    }
    #endif

    static func scanEmptyFolders(roots: [URL], ignoredPaths: [String]) -> [EmptyFolderItem] {
        let fm = FileManager.default
        var results: [EmptyFolderItem] = []
        var visited = 0
        for root in roots {
            guard fm.fileExists(atPath: root.path), !SafetyGuard.isIgnored(root, ignoredPaths: ignoredPaths) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                visited += 1
                if visited > 20_000 { break }
                guard !SafetyGuard.isIgnored(url, ignoredPaths: ignoredPaths) else {
                    enumerator.skipDescendants()
                    continue
                }
                guard let res = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .contentModificationDateKey]),
                      res.isDirectory == true, res.isPackage != true else { continue }
                if let contents = try? fm.contentsOfDirectory(atPath: url.path) {
                    let meaningful = contents.filter { $0 != ".DS_Store" && $0 != ".localized" }
                    if meaningful.isEmpty {
                        results.append(EmptyFolderItem(url: url, modifiedDate: res.contentModificationDate))
                    }
                }
            }
        }
        return results.sorted { $0.name.lowercased() < $1.name.lowercased() }.prefix(200).map { $0 }
    }

    // MARK: - 5. Space Lens Tree Scanner

    static func scanStorageNode(url: URL, ignoredPaths: [String]) -> StorageNode {
        let fm = FileManager.default
        guard let childrenURLs = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey],
            options: [.skipsPackageDescendants]
        ) else {
            return StorageNode(url: url, sizeBytes: 0, isDirectory: true)
        }

        var children: [StorageNode] = []
        var total: Int64 = 0
        for child in childrenURLs {
            if SafetyGuard.isIgnored(child, ignoredPaths: ignoredPaths) { continue }
            guard let res = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]),
                  res.isSymbolicLink != true else { continue }
            let isDir = res.isDirectory == true
            let size: Int64
            let count: Int
            if isDir {
                size = FileSizer.size(of: child, maxEntries: 18_000)
                count = (try? fm.contentsOfDirectory(atPath: child.path))?.count ?? 0
            } else {
                size = Int64(res.totalFileAllocatedSize ?? res.fileSize ?? 0)
                count = 1
            }
            total += size
            children.append(StorageNode(
                url: child,
                sizeBytes: size,
                isDirectory: isDir,
                itemCount: count
            ))
        }
        let sorted = children.sorted { $0.sizeBytes > $1.sizeBytes }
        return StorageNode(url: url, sizeBytes: total, isDirectory: true, itemCount: sorted.count, children: sorted)
    }

    // MARK: - 6. Protection (Local Heuristic Security + Browser Privacy Traces)

    static func scanProtection() -> (threats: [ThreatFinding], privacy: [PrivacyTraceItem], plistCount: Int, browserLocationCount: Int) {
        let fm = FileManager.default
        var threats: [ThreatFinding] = []
        let suspiciousKeywords = ["adware", "mackeeper", "searchbar", "spigot", "conduit", "genieo", "browserhijack", "cryptominer"]

        let agentDirs: [(String, URL)] = [
            ("User LaunchAgent", home.appendingPathComponent("Library/LaunchAgents")),
            ("System LaunchAgent", URL(fileURLWithPath: "/Library/LaunchAgents")),
            ("System LaunchDaemon", URL(fileURLWithPath: "/Library/LaunchDaemons"))
        ]

        var plistCount = 0
        for (category, dir) in agentDirs {
            guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for entry in entries where entry.pathExtension == "plist" {
                plistCount += 1
                let lower = entry.lastPathComponent.lowercased()
                if let kw = suspiciousKeywords.first(where: { lower.contains($0) }) {
                    threats.append(ThreatFinding(
                        id: entry.path,
                        name: entry.lastPathComponent,
                        reason: "Matched suspicious persistence keyword \"\(kw)\"",
                        category: category,
                        severity: .high,
                        url: entry,
                        sizeBytes: FileSizer.size(of: entry),
                        isSelected: false
                    ))
                } else if let dict = NSDictionary(contentsOf: entry) as? [String: Any],
                          let program = (dict["Program"] as? String) ?? (dict["ProgramArguments"] as? [String])?.first,
                          !fm.fileExists(atPath: program),
                          !program.hasPrefix("/usr/bin") {
                    threats.append(ThreatFinding(
                        id: entry.path,
                        name: entry.lastPathComponent,
                        reason: "Orphaned startup agent points to missing binary: \(program)",
                        category: category,
                        severity: .low,
                        url: entry,
                        sizeBytes: FileSizer.size(of: entry),
                        isSelected: false
                    ))
                }
            }
        }

        // Browser privacy caches/traces
        let browserTraces: [(String, String, String)] = [
            ("Safari", "Cache", "Library/Caches/com.apple.Safari"),
            ("Google Chrome", "Browser Cache", "Library/Caches/Google/Chrome"),
            ("Google Chrome", "Service Worker Cache", "Library/Application Support/Google/Chrome/Default/Service Worker/CacheStorage"),
            ("Arc", "Browser Cache", "Library/Caches/Arc"),
            ("Brave", "Browser Cache", "Library/Caches/BraveSoftware/Brave-Browser"),
            ("Microsoft Edge", "Browser Cache", "Library/Caches/Microsoft Edge"),
            ("Firefox", "Browser Cache", "Library/Caches/Firefox")
        ]
        var privacy: [PrivacyTraceItem] = []
        for (browser, kind, rel) in browserTraces {
            let url = home.appendingPathComponent(rel)
            guard fm.fileExists(atPath: url.path) else { continue }
            let sz = FileSizer.size(of: url, maxEntries: 15_000)
            guard sz > 64 * 1024 else { continue }
            privacy.append(PrivacyTraceItem(
                id: url.path,
                browserName: browser,
                traceKind: kind,
                url: url,
                sizeBytes: sz,
                isSelected: false
            ))
        }

        return (threats, privacy.sorted { $0.sizeBytes > $1.sizeBytes }, plistCount, browserTraces.count)
    }

    // MARK: - 7. Login & Background Items

    static func scanLoginItems() -> [LoginItemEntry] {
        let fm = FileManager.default
        let dirs: [(String, URL)] = [
            ("User Agent", home.appendingPathComponent("Library/LaunchAgents")),
            ("Global Agent", URL(fileURLWithPath: "/Library/LaunchAgents")),
            ("System Daemon", URL(fileURLWithPath: "/Library/LaunchDaemons"))
        ]
        var entries: [LoginItemEntry] = []
        for (scope, dir) in dirs {
            guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for file in files where file.pathExtension == "plist" {
                guard let dict = NSDictionary(contentsOf: file) as? [String: Any] else { continue }
                let label = (dict["Label"] as? String) ?? file.deletingPathExtension().lastPathComponent
                let program = (dict["Program"] as? String)
                    ?? (dict["ProgramArguments"] as? [String])?.first
                    ?? "Unknown executable"
                let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
                let keepAlive = (dict["KeepAlive"] as? Bool) ?? false
                let disabled = (dict["Disabled"] as? Bool) ?? false
                entries.append(LoginItemEntry(
                    id: file.path,
                    label: label,
                    program: program,
                    scope: scope,
                    plistURL: file,
                    runAtLoad: runAtLoad,
                    keepAlive: keepAlive,
                    isEnabled: !disabled
                ))
            }
        }
        return entries.sorted { $0.label.lowercased() < $1.label.lowercased() }
    }

    // MARK: - 8. Cloud Storage Cleanup

    static func scanCloudStorage(ignoredPaths: [String]) -> [CloudProviderSummary] {
        let fm = FileManager.default
        var candidates: [(String, String, URL, [Color])] = [
            ("iCloud Drive", "icloud.fill", home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDrive"), [.blue, .cyan])
        ]

        let cloudStorageDir = home.appendingPathComponent("Library/CloudStorage")
        if let folders = try? fm.contentsOfDirectory(at: cloudStorageDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for folder in folders {
                let name = folder.lastPathComponent
                if name.lowercased().contains("googledrive") || name.lowercased().contains("google drive") {
                    candidates.append(("Google Drive", "externaldrive.badge.icloud", folder, [.green, .teal]))
                } else if name.lowercased().contains("onedrive") {
                    candidates.append(("OneDrive", "cloud.fill", folder, [.indigo, .blue]))
                } else if name.lowercased().contains("dropbox") {
                    candidates.append(("Dropbox", "shippingbox.fill", folder, [.blue, .purple]))
                } else {
                    candidates.append((name, "icloud.and.arrow.down", folder, [.cyan, .blue]))
                }
            }
        }

        var summaries: [CloudProviderSummary] = []
        for (name, icon, url, colors) in candidates {
            guard fm.fileExists(atPath: url.path) else { continue }
            var totalBytes: Int64 = 0
            var count = 0
            var large: [ClutterItem] = []

            if let enumerator = fm.enumerator(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) {
                for case let file as URL in enumerator {
                    count += 1
                    if count > 10_000 { break }
                    guard !SafetyGuard.isIgnored(file, ignoredPaths: ignoredPaths) else { continue }
                    guard let res = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey]),
                          res.isRegularFile == true else { continue }
                    let sz = Int64(res.totalFileAllocatedSize ?? res.fileSize ?? 0)
                    totalBytes += sz
                    if sz >= 25 * 1_048_576 {
                        large.append(ClutterItem(
                            name: file.lastPathComponent,
                            url: file,
                            sizeBytes: sz,
                            modifiedDate: res.contentModificationDate,
                            fileKind: file.pathExtension.uppercased(),
                            category: .largeAndOld
                        ))
                    }
                }
            }

            summaries.append(CloudProviderSummary(
                id: url.path,
                name: name,
                systemImage: icon,
                rootURL: url,
                totalBytes: totalBytes,
                fileCount: count,
                largeFiles: large.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(25).map { $0 },
                accentColors: colors
            ))
        }
        return summaries
    }
}
