import SwiftUI
import ImageIO
#if os(macOS)
import AppKit
#endif

struct MyClutterView: View {
    @Bindable var store: MacBurnishStore
    @State private var activeCategory: ClutterCategory = .largeAndOld
    @State private var photosSource: PhotosSource = .photosApp
    @State private var photoMatchFilter: PhotoMatchFilter = .all
    @State private var confirmDeleteAllMacCopies = false
    @State private var confirmDeletePhotos = false

    private enum PhotosSource: String, CaseIterable, Identifiable {
        case photosApp = "Photos Library"
        case macFolders = "Mac Folders"
        var id: String { rawValue }
    }

    private enum PhotoMatchFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case exact = "Exact"
        case similar = "Similar"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Category", selection: $activeCategory) {
                    ForEach(ClutterCategory.allCases) { cat in
                        Text(cat.rawValue).tag(cat)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()

                Spacer(minLength: 8)

                if activeCategory == .similarImages && photosSource == .photosApp {
                    if store.photoAuthState == .authorized || store.photoAuthState == .limited {
                        Button {
                            Task { await store.scanPhotoDuplicates() }
                        } label: {
                            Label("Scan Photos", systemImage: "arrow.clockwise")
                        }
                        .appleGlassButton(prominent: false)
                        .fixedSize()
                        .disabled(store.photoScanPhase.isBusy)
                    }
                } else {
                    Button {
                        if let folder = MacActions.chooseFolder(prompt: "Scan Folder") {
                            Task { await store.scanClutter(customRoot: folder) }
                        }
                    } label: {
                        Label("Folder…", systemImage: "folder")
                    }
                    .appleGlassButton(prominent: false)
                    .fixedSize()
                    .help("Scan a specific folder or external drive on your Mac")
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            if activeCategory == .similarImages {
                photosHub
            } else if case .scanning(let progress, let status) = store.clutterPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch activeCategory {
                case .largeAndOld:
                    clutterList(items: $store.largeFiles, emptyTitle: "No Large Files", emptyMessage: "Files larger than \(store.settings.largeFileThresholdMB) MB will appear here.")
                case .downloads:
                    clutterList(items: $store.downloadItems, emptyTitle: "Downloads Folder Clear", emptyMessage: "Installers (.dmg, .pkg, .zip) and old downloads appear here.")
                case .duplicates:
                    duplicatesList
                case .similarImages:
                    photosHub
                case .emptyFolders:
                    emptyFoldersList
                case .aiClutter:
                    aiClutterList
                }
            }
        }
        .task {
            store.refreshPhotoAuthState()
            if store.clutterPhase == .idle {
                await store.scanClutter()
            }
        }
        .confirmationDialog(
            "Delete All Copies in Some Groups?",
            isPresented: $confirmDeleteAllMacCopies,
            titleVisibility: .visible
        ) {
            Button("Remove Selected Copies", role: .destructive) {
                let selected = store.duplicateGroups.flatMap { $0.items.filter(\.isSelected) }
                Task { await store.removeClutterURLs(selected.map(\.url)) }
            }
            Button("Keep Originals Instead") {
                store.autoSelectMacDuplicates()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("One or more duplicate groups have every copy selected. If you continue, no copy from those groups will remain.")
        }
        .confirmationDialog(
            "Move Selected Photos to Recently Deleted?",
            isPresented: $confirmDeletePhotos,
            titleVisibility: .visible
        ) {
            let count = store.photoDuplicateGroups.reduce(0) { $0 + $1.selectedCount }
            Button("Move \(count) \(count == 1 ? "Photo" : "Photos") to Recently Deleted", role: .destructive) {
                Task { await store.deleteSelectedPhotoDuplicates() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let allSelectedGroups = store.photoDuplicateGroups.filter(\.allSelected).count
            let warning = allSelectedGroups > 0
                ? "\n\nWarning: \(allSelectedGroups) \(allSelectedGroups == 1 ? "group has" : "groups have") every copy selected."
                : ""
            Text("Selected duplicates will be moved to Apple Photos' Recently Deleted album, where you can recover them for 30 days.\(warning)")
        }
    }

    private func clutterList(items: Binding<[ClutterItem]>, emptyTitle: String, emptyMessage: String) -> some View {
        VStack(spacing: 0) {
            if items.wrappedValue.isEmpty {
                NativeEmptyStateView(systemImage: "checkmark.circle", title: emptyTitle, message: emptyMessage)
            } else {
                List {
                    ForEach(items) { $item in
                        HStack(spacing: 10) {
                            Toggle("", isOn: $item.isSelected)
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                            fileIcon(for: item.url)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                Text(item.url.path)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            if let date = item.modifiedDate {
                                Text(ByteFormat.relativeDate(date))
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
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
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listStyle(.inset)

                let selected = items.wrappedValue.filter(\.isSelected)
                let bytes = selected.reduce(0) { $0 + $1.sizeBytes }
                actionBar(count: selected.count, bytes: bytes) {
                    Task { await store.removeClutterURLs(selected.map(\.url)) }
                }
            }
        }
    }

    // MARK: - Exact Mac File Duplicates

    private var duplicatesList: some View {
        VStack(spacing: 0) {
            if store.duplicateGroups.isEmpty {
                NativeEmptyStateView(
                    systemImage: "doc.on.doc",
                    title: "No Exact Duplicates",
                    message: "SHA-256 verified duplicate files across your Mac folders appear here. Use Folder… to scan any directory or external drive."
                )
            } else {
                HStack(spacing: 10) {
                    GlassStatusPill(
                        text: "\(store.duplicateGroups.count) \(store.duplicateGroups.count == 1 ? "group" : "groups")",
                        color: .orange,
                        systemImage: "doc.on.doc"
                    )
                    let scopeName = store.customClutterRoot?.lastPathComponent ?? "Home Folders"
                    Text("Scanned \(scopeName) · Full SHA-256 verified")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Auto-Select Dupes") {
                        store.autoSelectMacDuplicates()
                    }
                    .buttonStyle(.link)
                    .font(.callout)
                    Button("Deselect All") {
                        store.deselectAllMacDuplicates()
                    }
                    .buttonStyle(.link)
                    .font(.callout)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)

                Divider()

                List {
                    ForEach($store.duplicateGroups) { $group in
                        let allSelected = !group.items.isEmpty && group.items.allSatisfy(\.isSelected)
                        Section {
                            ForEach($group.items) { $item in
                                HStack(spacing: 10) {
                                    Toggle("", isOn: $item.isSelected)
                                        .toggleStyle(.checkbox)
                                        .labelsHidden()
                                    clutterThumbnailOrIcon(for: item.url, size: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(item.name)
                                                .font(.callout.weight(.medium))
                                                .lineLimit(1)
                                            if !item.isSelected && item.id == group.items.first?.id {
                                                StatusPill(text: "Original", color: .green)
                                            }
                                        }
                                        Text(item.url.path)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer()
                                    if let date = item.modifiedDate {
                                        Text(ByteFormat.relativeDate(date))
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Button {
                                        MacActions.revealInFinder(item.url)
                                    } label: {
                                        Image(systemName: "magnifyingglass")
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Reveal in Finder")
                                }
                                .padding(.vertical, 2)
                            }
                        } header: {
                            HStack(spacing: 8) {
                                Text("\(group.items.count) copies · \(ByteFormat.compact(from: group.fileSize)) each")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                if allSelected {
                                    StatusPill(text: "All copies selected", color: .orange)
                                } else {
                                    StatusPill(text: "Original kept", color: .green)
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)

                let selected = store.duplicateGroups.flatMap { $0.items.filter(\.isSelected) }
                let bytes = selected.reduce(0) { $0 + $1.sizeBytes }
                let hasAllSelectedGroup = store.duplicateGroups.contains { !$0.items.isEmpty && $0.items.allSatisfy(\.isSelected) }
                HStack(spacing: 10) {
                    Text("\(selected.count) \(selected.count == 1 ? "file" : "files") selected")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if hasAllSelectedGroup {
                        Label("All copies selected in a group", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                    Button {
                        if hasAllSelectedGroup {
                            confirmDeleteAllMacCopies = true
                        } else {
                            Task { await store.removeClutterURLs(selected.map(\.url)) }
                        }
                    } label: {
                        Label("Remove \(ByteFormat.compact(from: bytes))", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .disabled(selected.isEmpty)
                }
                .floatingGlassBar()
            }
        }
    }

    // MARK: - Photos Hub (Apple Photos App + Mac Folder Similar Images)

    private var photosHub: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Photo Source", selection: $photosSource) {
                    ForEach(PhotosSource.allCases) { source in
                        Text(source.rawValue).tag(source)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()

                if photosSource == .photosApp && !store.photoDuplicateGroups.isEmpty {
                    Divider()
                        .frame(height: 16)

                    Picker("Match Type", selection: $photoMatchFilter) {
                        ForEach(PhotoMatchFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }

                Spacer(minLength: 8)

                if photosSource == .photosApp && !store.photoDuplicateGroups.isEmpty {
                    Button("Keep Best Only") {
                        store.autoSelectPhotoDuplicates()
                    }
                    .buttonStyle(.link)
                    .font(.callout)
                    Button("Deselect All") {
                        store.deselectAllPhotoDuplicates()
                    }
                    .buttonStyle(.link)
                    .font(.callout)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 9)

            Divider()

            if photosSource == .photosApp {
                photosLibraryDuplicatesView
            } else if case .scanning(let progress, let status) = store.clutterPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                similarImagesList
            }
        }
    }

    @ViewBuilder
    private var photosLibraryDuplicatesView: some View {
        switch store.photoAuthState {
        case .notDetermined:
            NativeEmptyStateView(
                systemImage: "photo.stack",
                title: "Find Duplicate Photos in Photos App",
                message: "Scan your Apple Photos library on-device for exact and visually similar duplicates. Selected photos are moved safely to Recently Deleted.",
                buttonTitle: "Allow Access & Scan Photos",
                action: {
                    Task { await store.requestAndScanPhotoDuplicates() }
                }
            )
        case .denied:
            NativeEmptyStateView(
                systemImage: "lock.shield",
                title: "Photos Access Required",
                message: "Enable Photos access for MacBurnish in System Settings → Privacy & Security → Photos to scan your library.",
                buttonTitle: "Open Privacy Settings",
                action: {
                    MacActions.openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")
                }
            )
        case .authorized, .limited:
            if case .scanning(let progress, let status) = store.photoScanPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 320)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.photoScanPhase == .idle {
                NativeEmptyStateView(
                    systemImage: "photo.stack",
                    title: "Ready to Scan Photos Library",
                    message: "On-device perceptual hashing finds exact and near-identical photos while keeping your highest-resolution or favorited copy.",
                    buttonTitle: "Scan Photos Library",
                    action: {
                        Task { await store.scanPhotoDuplicates() }
                    }
                )
            } else if store.photoDuplicateGroups.isEmpty {
                NativeEmptyStateView(
                    systemImage: "checkmark.circle",
                    title: "No Duplicate Photos Found",
                    message: "Your Photos library looks clean — no exact or visually similar duplicates were detected.",
                    buttonTitle: "Scan Again",
                    action: {
                        Task { await store.scanPhotoDuplicates() }
                    }
                )
            } else {
                let visibleGroups = store.photoDuplicateGroups.filter { group in
                    switch photoMatchFilter {
                    case .all: return true
                    case .exact: return group.isExactMatch
                    case .similar: return !group.isExactMatch
                    }
                }

                if visibleGroups.isEmpty {
                    NativeEmptyStateView(
                        systemImage: "photo.stack",
                        title: photoMatchFilter == .exact ? "No Exact Matches" : "No Similar Photos",
                        message: "Try switching the match filter to All to view all duplicate groups."
                    )
                } else {
                    // Single vertical ScrollView + LazyVStack with wrapping LazyVGrid (no nested horizontal ScrollView stealing wheel events)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(visibleGroups) { group in
                                photoDuplicateGroupSection(group)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                let selectedCount = store.photoDuplicateGroups.reduce(0) { $0 + $1.selectedCount }
                let selectedBytes = store.photoDuplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
                let hasAllSelected = store.photoDuplicateGroups.contains(where: \.allSelected)

                HStack(spacing: 10) {
                    Text("\(selectedCount) \(selectedCount == 1 ? "photo" : "photos") selected")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if selectedBytes > 0 {
                        Text("· \(ByteFormat.compact(from: selectedBytes))")
                            .font(.callout.weight(.medium))
                            .monospacedDigit()
                    }
                    if hasAllSelected {
                        Label("All copies selected in a group", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                    } else {
                        Text("· Moves to Recently Deleted")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        confirmDeletePhotos = true
                    } label: {
                        Label("Delete \(selectedCount) \(selectedCount == 1 ? "Photo" : "Photos")", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .tint(.red)
                    .disabled(selectedCount == 0)
                }
                .floatingGlassBar()
            }
        }
    }

    private let photoCardColumns = [
        GridItem(.adaptive(minimum: 146, maximum: 170), spacing: 12, alignment: .topLeading)
    ]

    private func photoDuplicateGroupSection(_ group: PhotoDuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                StatusPill(
                    text: group.isExactMatch ? "Exact Match" : "Similar",
                    color: group.isExactMatch ? .red : .orange
                )
                Text("\(group.items.count) photos")
                    .font(.caption.weight(.semibold))
                if group.allSelected {
                    StatusPill(text: "All copies selected", color: .orange)
                } else {
                    StatusPill(text: "Best kept", color: .green)
                }
                Spacer()
            }

            LazyVGrid(columns: photoCardColumns, alignment: .leading, spacing: 12) {
                ForEach(group.items) { item in
                    photoDuplicateCard(item: item, groupID: group.id)
                }
            }

            Divider()
                .padding(.top, 6)
        }
    }

    private func photoDuplicateCard(item: PhotoDuplicateItem, groupID: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                PhotoAssetThumbnailView(localIdentifier: item.id, size: 128)
                    .frame(width: 128, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                item.isSelected ? Color.red.opacity(0.85) : (item.isBestKeep ? Color.green.opacity(0.85) : Color(nsColor: .separatorColor).opacity(0.4)),
                                lineWidth: item.isSelected || item.isBestKeep ? 2 : 0.5
                            )
                    }

                HStack {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { item.isSelected },
                            set: { _ in store.togglePhotoDuplicateSelection(groupID: groupID, photoID: item.id) }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .padding(4)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Spacer()
                    if item.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(.pink)
                            .padding(4)
                            .background(.thinMaterial, in: Circle())
                    }
                }
                .padding(5)
            }
            .onTapGesture {
                store.togglePhotoDuplicateSelection(groupID: groupID, photoID: item.id)
            }

            HStack(spacing: 4) {
                if item.isBestKeep {
                    StatusPill(text: "Best", color: .green)
                }
                Text(item.filename)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(width: 128, alignment: .leading)

            HStack(spacing: 4) {
                Text(item.resolutionText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if item.fileSizeBytes > 0 {
                    Text("· \(ByteFormat.compact(from: item.fileSizeBytes))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
            .lineLimit(1)
            .frame(width: 128, alignment: .leading)

            if let date = item.creationDate {
                Text(date, style: .date)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    // MARK: - Similar Image Files on Mac Disk

    private var similarImagesList: some View {
        VStack(spacing: 0) {
            if store.similarImageGroups.isEmpty {
                NativeEmptyStateView(
                    systemImage: "photo.on.rectangle.angled",
                    title: "No Similar Images on Mac",
                    message: "Visually similar image files inside your scanned Mac folders appear here. Use Folder… to scan any directory."
                )
            } else {
                List {
                    ForEach($store.similarImageGroups) { $group in
                        Section("Similar Group (\(group.items.count) photos)") {
                            ForEach($group.items) { $item in
                                HStack(spacing: 10) {
                                    Toggle("", isOn: $item.isSelected)
                                        .toggleStyle(.checkbox)
                                        .labelsHidden()
                                    clutterThumbnailOrIcon(for: item.url, size: 38)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.name).font(.callout.weight(.medium))
                                        Text(item.url.path)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer()
                                    Text(ByteFormat.compact(from: item.sizeBytes))
                                        .font(.callout)
                                        .monospacedDigit()
                                    Button {
                                        MacActions.revealInFinder(item.url)
                                    } label: {
                                        Image(systemName: "magnifyingglass")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)

                let selected = store.similarImageGroups.flatMap { $0.items.filter(\.isSelected) }
                let bytes = selected.reduce(0) { $0 + $1.sizeBytes }
                actionBar(count: selected.count, bytes: bytes) {
                    Task { await store.removeClutterURLs(selected.map(\.url)) }
                }
            }
        }
    }

    @ViewBuilder
    private func clutterThumbnailOrIcon(for url: URL, size: CGFloat) -> some View {
        let ext = url.pathExtension.lowercased()
        if ["jpg", "jpeg", "png", "heic", "webp", "tiff", "gif"].contains(ext) {
            FileThumbnailView(url: url, size: size)
        } else {
            fileIcon(for: url)
        }
    }

    private var emptyFoldersList: some View {
        VStack(spacing: 0) {
            if store.emptyFolders.isEmpty {
                NativeEmptyStateView(systemImage: "folder", title: "No Empty Folders", message: "Empty directories discovered inside your scanned folders appear here.")
            } else {
                List {
                    ForEach($store.emptyFolders) { $folder in
                        HStack(spacing: 10) {
                            Toggle("", isOn: $folder.isSelected)
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                            Image(systemName: "folder")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(folder.name).font(.callout.weight(.medium))
                                Text(folder.url.path)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Button {
                                MacActions.revealInFinder(folder.url)
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.inset)

                Divider()
                let selected = store.emptyFolders.filter(\.isSelected)
                HStack {
                    Button("Select All") {
                        for i in store.emptyFolders.indices {
                            store.emptyFolders[i].isSelected = true
                        }
                    }
                    .buttonStyle(.link)
                    Spacer()
                    Button {
                        Task { await store.removeEmptyFolders(selected) }
                    } label: {
                        Label("Remove \(selected.count) \(selected.count == 1 ? "Folder" : "Folders")", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .disabled(selected.isEmpty)
                }
                .floatingGlassBar()
            }
        }
    }

    private var aiClutterList: some View {
        let items = store.aiClutterItems
        return VStack(spacing: 0) {
            if items.isEmpty {
                NativeEmptyStateView(
                    systemImage: "cpu",
                    title: "No AI Caches Found",
                    message: "Local caches and model weights from Claude, Cursor, Windsurf, Copilot, Ollama, and HuggingFace appear here.",
                    buttonTitle: "Scan Cleanup",
                    action: { Task { await store.scanCleanup() } }
                )
            } else {
                List(items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: "cpu")
                            .foregroundStyle(.purple)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(.callout.weight(.medium))
                            Text("\(item.detail) · \(item.url.path)")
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
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
            }
        }
    }

    private func actionBar(count: Int, bytes: Int64, onRemove: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text("\(count) \(count == 1 ? "item" : "items") selected")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
                Button(action: onRemove) {
                    Label("Remove \(ByteFormat.compact(from: bytes))", systemImage: "trash")
                }
                .appleGlassButton(prominent: true)
                .disabled(count == 0)
            }
            .floatingGlassBar()
        }
    }

    @ViewBuilder
    private func fileIcon(for url: URL) -> some View {
        #if os(macOS)
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .frame(width: 22, height: 22)
        #else
        Image(systemName: "doc")
        #endif
    }
}

// MARK: - Cached Thumbnail Views

#if os(macOS)
@MainActor
private final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 400
    }

    func image(for key: String) -> NSImage? {
        cache.object(forKey: key as NSString)
    }

    func set(_ image: NSImage, for key: String) {
        cache.setObject(image, forKey: key as NSString)
    }
}

private struct PhotoAssetThumbnailView: View {
    let localIdentifier: String
    let size: CGFloat
    @State private var image: NSImage?

    private var cacheKey: String {
        "ph:\(localIdentifier):\(Int(size))"
    }

    var body: some View {
        let displayImage = image ?? ThumbnailCache.shared.image(for: cacheKey)
        Group {
            if let displayImage {
                Image(nsImage: displayImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(Color.primary.opacity(0.06))
                    .overlay {
                        Image(systemName: "photo")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                    }
            }
        }
        .task(id: localIdentifier) {
            let key = cacheKey
            if let cached = ThumbnailCache.shared.image(for: key) {
                if self.image == nil {
                    self.image = cached
                }
                return
            }
            let fetched = await PhotosDuplicateEngine.fetchThumbnail(
                localIdentifier: localIdentifier,
                size: CGSize(width: size * 2, height: size * 2)
            )
            guard !Task.isCancelled, let fetched else { return }
            ThumbnailCache.shared.set(fetched, for: key)
            self.image = fetched
        }
    }
}

private struct FileThumbnailView: View {
    let url: URL
    let size: CGFloat
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: min(size, 26), height: min(size, 26))
                    .frame(width: size, height: size)
            }
        }
        .task(id: url.path) {
            let key = "file:\(url.path):\(Int(size))"
            if let cached = ThumbnailCache.shared.image(for: key) {
                self.image = cached
                return
            }
            let targetURL = url
            let maxPx = Int(size * 2)
            let loaded = await Task.detached(priority: .utility) { () -> NSImage? in
                guard let source = CGImageSourceCreateWithURL(targetURL as CFURL, nil) else { return nil }
                let opts: [CFString: Any] = [
                    kCGImageSourceThumbnailMaxPixelSize: maxPx,
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true
                ]
                guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }.value
            if let loaded {
                ThumbnailCache.shared.set(loaded, for: key)
                self.image = loaded
            }
        }
    }
}
#endif
