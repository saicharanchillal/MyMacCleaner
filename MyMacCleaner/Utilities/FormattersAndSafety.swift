import Foundation
#if os(macOS)
import AppKit
#endif

nonisolated enum ByteFormat {
    static func string(from bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }

    static func compact(from bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB, .useBytes]
        formatter.countStyle = .file
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: max(0, bytes))
    }

    static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "Unknown" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

nonisolated enum SafetyGuard {
    /// Core macOS paths that must never be deleted by automated cleanup.
    private static let protectedPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/etc",
        "/private/etc",
        "/Library/Apple",
        "/Library/CoreServices"
    ]

    /// Strict paths blocked even from standard cleanup (allows explicit receipt removal separately).
    private static let varProtectedPrefixes: [String] = [
        "/var",
        "/private/var/db"
    ]

    static func isProtected(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        if isCoreProtected(path) { return true }
        return varProtectedPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// True only for immutable macOS system paths or user root folders.
    static func isCoreProtected(_ rawPath: String) -> Bool {
        let path = URL(fileURLWithPath: rawPath).standardizedFileURL.path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let protectedExact: Set<String> = [
            "/",
            home,
            "\(home)/Documents",
            "\(home)/Desktop",
            "\(home)/Pictures",
            "\(home)/Movies",
            "\(home)/Music",
            "\(home)/Library",
            "\(home)/Downloads",
            "/Applications",
            "/Library"
        ]
        if protectedExact.contains(path) {
            return true
        }
        return protectedPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// Explicit allowlist for system-level package receipts when uninstalling an app.
    static func isSafeAppUninstallPath(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        if isCoreProtected(path) { return false }
        if path.hasPrefix("/private/var/db/receipts/") || path.hasPrefix("/var/db/receipts/") {
            return path.hasSuffix(".bom") || path.hasSuffix(".plist")
        }
        return !varProtectedPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func isIgnored(_ url: URL, ignoredPaths: [String]) -> Bool {
        let path = url.standardizedFileURL.path
        return ignoredPaths.contains { ignored in
            let std = URL(fileURLWithPath: ignored).standardizedFileURL.path
            return path == std || path.hasPrefix(std + "/")
        }
    }

    static func removeItem(at url: URL, moveToTrash: Bool) -> Result<Int64, Error> {
        guard !isProtected(url) else {
            return .failure(NSError(
                domain: "MyMacCleaner.Safety",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Protected system path cannot be removed: \(url.path)"]
            ))
        }

        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else {
            return .success(0)
        }

        let size = FileSizer.size(of: url)
        do {
            if moveToTrash {
                try fm.trashItem(at: url, resultingItemURL: nil)
            } else {
                try fm.removeItem(at: url)
            }
            return .success(size)
        } catch {
            return .failure(error)
        }
    }

    /// Safely removes system-level leftovers/receipts using a single macOS administrator prompt.
    static func removePrivilegedUninstallItems(urls: [URL]) -> (success: Bool, removed: Int, message: String) {
        let safePaths = urls.filter { isSafeAppUninstallPath($0) }.map(\.standardizedFileURL.path)
        guard !safePaths.isEmpty else {
            return (true, 0, "No eligible system items")
        }
        let quoted = safePaths.map { path in
            "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }.joined(separator: " ")
        let result = MacActions.runWithAdminPrompt(shellCommand: "/bin/rm -rf -- \(quoted)")
        return (result.success, result.success ? safePaths.count : 0, result.message)
    }

    static func emptyTrashContents() -> (reclaimed: Int64, count: Int, errors: [String]) {
        let fm = FileManager.default
        let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        guard let entries = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) else {
            return (0, 0, [])
        }
        var reclaimed: Int64 = 0
        var count = 0
        var errors: [String] = []
        for entry in entries {
            let size = FileSizer.size(of: entry)
            do {
                try fm.removeItem(at: entry)
                reclaimed += size
                count += 1
            } catch {
                errors.append("\(entry.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return (reclaimed, count, errors)
    }
}

nonisolated enum FileSizer {
    static func size(of url: URL, maxEntries: Int = 50_000) -> Int64 {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]
        guard let values = try? url.resourceValues(forKeys: keys) else {
            return 0
        }
        if values.isSymbolicLink == true { return 0 }
        if values.isDirectory != true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey],
            options: [.skipsPackageDescendants]
        ) else {
            return 0
        }

        var total: Int64 = 0
        var visited = 0
        for case let fileURL as URL in enumerator {
            visited += 1
            if visited > maxEntries { break }
            guard let res = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]) else {
                continue
            }
            if res.isSymbolicLink == true { continue }
            if res.isRegularFile == true {
                total += Int64(res.totalFileAllocatedSize ?? res.fileAllocatedSize ?? res.fileSize ?? 0)
            }
        }
        return total
    }

    static func modifiedDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    static func lastUsedDate(of url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: [.contentAccessDateKey, .contentModificationDateKey])
        return values?.contentAccessDate ?? values?.contentModificationDate
    }
}

nonisolated enum ShellRunner {
    static func run(_ executable: String, arguments: [String] = [], timeout: TimeInterval = 12) -> (output: String, exitCode: Int32) {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
        } catch {
            return (error.localizedDescription, -1)
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            return ("Timed out", -2)
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8) ?? ""
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), process.terminationStatus)
        #else
        return ("", -1)
        #endif
    }

    static func findExecutable(named name: String) -> String? {
        let candidates = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
            "/bin/\(name)"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

enum MacActions {
    static func revealInFinder(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.activateFileViewerSelecting([url])
        #endif
    }

    static func openURL(_ string: String) {
        #if os(macOS)
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    static func openApp(at path: String) {
        #if os(macOS)
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
        #endif
    }

    static func isAppRunning(bundleID: String?, url: URL) -> Bool {
        #if os(macOS)
        let targetPath = url.standardizedFileURL.path
        return NSWorkspace.shared.runningApplications.contains { app in
            if let bundleID, app.bundleIdentifier == bundleID { return true }
            if let appURL = app.bundleURL?.standardizedFileURL.path, appURL == targetPath { return true }
            return false
        }
        #else
        return false
        #endif
    }

    @discardableResult
    static func quitApp(bundleID: String?, url: URL) -> Bool {
        #if os(macOS)
        let targetPath = url.standardizedFileURL.path
        let matches = NSWorkspace.shared.runningApplications.filter { app in
            if let bundleID, app.bundleIdentifier == bundleID { return true }
            if let appURL = app.bundleURL?.standardizedFileURL.path, appURL == targetPath { return true }
            return false
        }
        guard !matches.isEmpty else { return true }
        var ok = true
        for app in matches {
            if !app.terminate() {
                ok = app.forceTerminate() && ok
            }
        }
        return ok
        #else
        return true
        #endif
    }

    static func openTerminal(with command: String) {
        #if os(macOS)
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """
        _ = ShellRunner.run("/usr/bin/osascript", arguments: ["-e", script], timeout: 5)
        #endif
    }

    static func copyToClipboard(_ text: String) {
        #if os(macOS)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        #endif
    }

    static func chooseFolder(prompt: String = "Choose Folder") -> URL? {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = prompt
        panel.showsHiddenFiles = false
        return panel.runModal() == .OK ? panel.url : nil
        #else
        return nil
        #endif
    }

    static func checkFullDiskAccess() -> Bool {
        let testURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Safari")
        guard FileManager.default.fileExists(atPath: testURL.path) else {
            return true
        }
        return (try? FileManager.default.contentsOfDirectory(atPath: testURL.path)) != nil
    }

    nonisolated static func runWithAdminPrompt(shellCommand: String) -> (success: Bool, message: String) {
        #if os(macOS)
        let escaped = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "do shell script \"\(escaped)\" with administrator privileges"
        let result = ShellRunner.run("/usr/bin/osascript", arguments: ["-e", script], timeout: 60)
        if result.exitCode == 0 {
            return (true, result.output.isEmpty ? "Completed successfully" : result.output)
        } else {
            return (false, result.output.isEmpty ? "Cancelled or failed" : result.output)
        }
        #else
        return (false, "macOS only")
        #endif
    }
}
