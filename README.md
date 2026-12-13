<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/icon-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/icon-light.png">
    <img alt="MyMacCleaner App Icon" src="docs/assets/icon-light.png" width="128" height="128">
  </picture>

  <h1>MyMacCleaner</h1>

  <p><strong>Native macOS SwiftUI cleaner, complete app uninstaller, system monitor, and duplicate file &amp; Photos finder with Liquid Glass UI.</strong></p>

  <p>
    <a href="https://github.com/saicharanchillal/MyMacCleaner/releases/latest">
      <img src="https://img.shields.io/github/v/release/saicharanchillal/MyMacCleaner?label=Download&color=007AFF&cacheSeconds=300" alt="Latest Release">
    </a>
    <img src="https://img.shields.io/badge/macOS-15.0%2B-000000?logo=apple&logoColor=white" alt="macOS 15+">
    <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
    <a href="LICENSE">
      <img src="https://img.shields.io/github/license/saicharanchillal/MyMacCleaner?color=green" alt="MIT License">
    </a>
  </p>

  <p>
    <a href="https://github.com/saicharanchillal/MyMacCleaner/releases/latest"><strong>⬇ Download Latest DMG</strong></a>
    &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a>
    &nbsp;·&nbsp;
    <a href="#features">Features</a>
    &nbsp;·&nbsp;
    <a href="#installation">Installation</a>
    &nbsp;·&nbsp;
    <a href="#build-from-source">Build from Source</a>
  </p>
</div>

---

Designed with Apple's native UI language and **Liquid Glass** on macOS 26+ (with clean material fallbacks on macOS 15), plus automatic **Light &amp; Dark Mode** Dock icons that follow your macOS appearance setting.

## Screenshots

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/smart-care-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/smart-care-light.png">
    <img alt="MyMacCleaner Smart Care Dashboard" src="docs/assets/smart-care-light.png" width="100%">
  </picture>
</p>

| Cleanup (Safety Recommendations) | Performance (Live Telemetry) |
| :---: | :---: |
| ![Cleanup](docs/assets/cleanup.png) | ![Performance](docs/assets/performance.png) |

| Space Lens (Disk Treemap) | Smart Care (Dark Mode) |
| :---: | :---: |
| ![Space Lens](docs/assets/space-lens.png) | ![Smart Care Dark](docs/assets/smart-care-dark.png) |

## Installation

1. Download the latest **`MyMacCleaner-*.dmg`** from [GitHub Releases](https://github.com/saicharanchillal/MyMacCleaner/releases/latest).
2. Open the DMG and drag **MyMacCleaner** into **Applications**.
3. **First launch (unsigned open-source build):**
   macOS Gatekeeper may show an *"unidentified developer"* prompt on first open because this build is ad-hoc signed.
   - Try opening **MyMacCleaner** once, then go to **System Settings → Privacy &amp; Security** and click **Open Anyway**.
   - Or run this once in Terminal:
     ```bash
     xattr -cr /Applications/MyMacCleaner.app
     ```

## Features

- **Smart Care**: Unified health overview with a 4-stage animated cleaning flow (Overview → Live Cleaning → Review & Permissions → Done), exact permission diagnostics (`Full Disk Access`, `Admin Approval`, `App In Use`, `System Protected`), retry/exclude controls, and inline Project Build Artifacts review.
- **Cleanup**: Scans System Junk, Coding &amp; Dev Junk (Xcode DerivedData/Archives/Previews, SwiftPM, npm, Yarn, pnpm, pip, Cargo, Go, Gradle, Maven, Docker, Playwright, Puppeteer, etc.), Terminal &amp; Shell junk, AI tool caches, Mail Attachments, Trash, and Project Artifacts (`node_modules`, `.next`, `.build`, `target`, `.venv`, `Pods`, `vendor`), with Safety Recommendations (`Safe` / `Review` / `Keep`).
- **Protection**: Heuristic LaunchAgents/LaunchDaemons inspection with scanned-item counts and timestamps, browser privacy trace cleanup, and quick links to macOS Privacy &amp; Security permissions.
- **Performance**: Live CPU &amp; Memory sparkline charts (Swift Charts), memory/system maintenance tasks, and Login &amp; Background Items overview.
- **Applications**: Complete App Uninstaller (removes associated user/system files, containers, preferences, launch agents, and receipts with admin prompt when needed), Reset App, orphaned leftovers finder, and Homebrew updates check.
- **My Clutter**:
  - **Large &amp; Old Files** &amp; **Downloads** cleanup.
  - **Exact Mac Duplicates**: Two-stage hash with full SHA-256 verification, inline image thumbnails, `Auto-Select Dupes` (keeps original), and all-copies-selected safeguards.
  - **Photos App Duplicates (PhotoKit)**: On-device perceptual hashing (dHash) finds exact and visually similar duplicate photos inside Apple's Photos library, ranks the best copy to keep (`Favorite` → highest resolution → largest size → oldest date), displays thumbnail cards, and moves selected duplicates safely to **Recently Deleted**.
  - **Mac Folder Similar Images**, **Empty Folders**, and **AI Caches**.
- **Space Lens**: Interactive disk usage treemap with breadcrumb navigation and live hover readouts.
- **Cloud Cleanup &amp; Tools**: Quick overview of cloud storage caches, system utilities, and grouped macOS Settings.
- **Menu Bar Monitor**: Live health, storage, memory, CPU, battery, and network popover.

## Permissions

- **Photos Access** (`NSPhotoLibraryUsageDescription`): Optional — requested only when scanning Apple's Photos app under **My Clutter → Photos → Photos Library**.
- **Full Disk Access**: Optional — grants deeper visibility into protected caches and system folders (link available in **Settings**).

## Safety

- Files are moved to **Trash** by default (configurable in **Settings**).
- Duplicate photos removed from Apple Photos are moved to **Recently Deleted** (recoverable for 30 days).
- Direct filesystem scans explicitly skip `.photoslibrary` packages and core system paths, and built-in self-protection prevents MyMacCleaner from ever deleting its own running `.app` bundle or `DerivedData` folder.

## Requirements

- macOS 15.0 or later (Liquid Glass enabled automatically on macOS 26+)
- Xcode 26 or later (Swift 6) to build from source

## Build from Source

```bash
git clone https://github.com/saicharanchillal/MyMacCleaner.git
cd MyMacCleaner
open MyMacCleaner.xcodeproj
```

Select the **`MyMacCleaner`** scheme and **My Mac**, then press `⌘R`.

## Publishing New Releases

This repo includes [`.github/workflows/release.yml`](.github/workflows/release.yml). Pushing any version tag (`v1.0.3`, `v1.1.0`, etc.) automatically builds a Release `.app`, packages a `.dmg`, and publishes it on GitHub Releases:

```bash
git tag vX.Y.Z
git push origin vX.Y.Z
```

## License

Released under the [MIT License](LICENSE).
