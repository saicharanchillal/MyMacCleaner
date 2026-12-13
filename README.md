# MyMacCleaner

A native macOS SwiftUI utility for cleaning junk files, uninstalling apps completely, managing startup items, visualizing disk usage, and finding duplicate files & photos.

Designed with Apple's native UI language and **Liquid Glass** on macOS 26+ (with clean material fallbacks on macOS 15). Includes automatic **Light & Dark Mode** app icons.

## Features

- **Smart Care**: One-click health overview and scan summary across Cleanup, Protection, Performance, Applications, and My Clutter.
- **Cleanup**: Scans System Junk, Coding & Dev Junk (Xcode DerivedData/Archives/Previews, SwiftPM, npm, Yarn, pnpm, pip, Cargo, Go, Gradle, Maven, Docker, Playwright, Puppeteer, etc.), Terminal & Shell junk, AI tool caches, Mail Attachments, Trash, and Project Artifacts (`node_modules`, `.next`, `.build`, `target`, `.venv`, `Pods`, `vendor`), with Safety Recommendations (`Safe` / `Review` / `Keep`).
- **Protection**: Heuristic LaunchAgents/LaunchDaemons inspection, browser privacy trace cleanup, and quick links to macOS Privacy & Security permissions.
- **Performance**: Live CPU & Memory charts (Swift Charts), memory/system maintenance tasks, and Login & Background Items overview.
- **Applications**: Complete App Uninstaller (removes associated user/system files, containers, preferences, launch agents, and receipts with admin prompt when needed), Reset App, orphaned leftovers finder, and Homebrew updates check.
- **My Clutter**:
  - **Large & Old Files** & **Downloads** cleanup.
  - **Exact Mac Duplicates**: Two-stage hash with full SHA-256 verification, inline image thumbnails, `Auto-Select Dupes` (keeps original), and all-copies-selected safeguards.
  - **Photos App Duplicates (PhotoKit)**: On-device perceptual hashing (dHash) finds exact and visually similar duplicate photos inside Apple's Photos library, ranks the best copy to keep (`Favorite` → highest resolution → largest size → oldest date), shows thumbnail cards, and moves selected duplicates safely to **Recently Deleted**.
  - **Mac Folder Similar Images**, **Empty Folders**, and **AI Caches**.
- **Space Lens**: Interactive disk usage treemap with breadcrumb navigation and hover readouts.
- **Cloud Cleanup & Tools**: Quick overview of cloud storage caches, system utilities, and grouped macOS Settings.
- **Menu Bar Monitor**: Live health, storage, memory, CPU, battery, and network popover.

## Requirements

- macOS 15.0 or later (Liquid Glass styling enabled automatically on macOS 26+)
- Xcode 26 or later (Swift 6)

## Getting Started

1. Open `MyMacCleaner.xcodeproj` in Xcode.
2. Select the `MyMacCleaner` scheme and **My Mac** run destination.
3. Build and run (`⌘R`).

## Permissions

- **Photos Access** (`NSPhotoLibraryUsageDescription`): Optional — requested only when scanning Apple's Photos app under **My Clutter → Photos → Photos Library**.
- **Full Disk Access**: Optional — grants deeper visibility into protected caches and system folders (link available in **Settings**).

## Safety

- Files are moved to **Trash** by default (configurable in **Settings**).
- Duplicate photos removed from Apple Photos are moved to **Recently Deleted** (recoverable for 30 days).
- Direct filesystem scans explicitly skip `.photoslibrary` packages and core system paths.
