import SwiftUI

struct SpaceLensView: View {
    @Bindable var store: MacBurnishStore
    @State private var hoveredID: String?

    private let palette: [Color] = [
        .blue, .teal, .indigo, .cyan, .green, .orange, .purple, .mint
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Breadcrumb toolbar bar
            HStack(spacing: 10) {
                AppleGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            if let folder = MacActions.chooseFolder(prompt: "Inspect Folder") {
                                Task { await store.scanSpaceLens(url: folder, push: false) }
                            }
                        } label: {
                            Label("Choose Folder…", systemImage: "folder")
                        }
                        .appleGlassButton(prominent: false)

                        if store.spaceLensStack.count > 1 {
                            Button {
                                withAnimation(.snappy) { store.popSpaceLens() }
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                            }
                            .appleGlassButton(prominent: false)
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(store.spaceLensStack.enumerated()), id: \.element.id) { idx, node in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(node.name)
                                .font(.callout.weight(idx == store.spaceLensStack.count - 1 ? .semibold : .regular))
                                .foregroundStyle(idx == store.spaceLensStack.count - 1 ? .primary : .secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .appleGlassCapsule()
                }
                Spacer()
                if let current = store.currentSpaceNode {
                    GlassStatusPill(text: ByteFormat.string(from: current.sizeBytes), color: .blue, systemImage: "internaldrive")
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            if case .scanning(let progress, let status) = store.spaceLensPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let current = store.currentSpaceNode {
                HSplitView {
                    // Interactive Treemap Canvas
                    GeometryReader { geo in
                        let rects = TreemapLayout.compute(
                            nodes: Array(current.children.prefix(18)),
                            in: CGRect(origin: .zero, size: geo.size)
                        )
                        ZStack(alignment: .topLeading) {
                            ForEach(Array(rects.enumerated()), id: \.element.id) { idx, item in
                                let isHovered = hoveredID == item.id
                                let color = palette[idx % palette.count]
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(color.opacity(isHovered ? 0.90 : 0.72))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 2)
                                    }
                                    .overlay(alignment: .topLeading) {
                                        if item.rect.width > 72 && item.rect.height > 44 {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.node.name)
                                                    .font(.callout.weight(.semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text(ByteFormat.compact(from: item.node.sizeBytes))
                                                    .font(.caption)
                                                    .foregroundStyle(.white.opacity(0.85))
                                                    .monospacedDigit()
                                            }
                                            .padding(8)
                                        }
                                    }
                                    .frame(width: max(4, item.rect.width), height: max(4, item.rect.height))
                                    .position(x: item.rect.midX, y: item.rect.midY)
                                    .onHover { hovering in
                                        hoveredID = hovering ? item.id : nil
                                    }
                                    .onTapGesture {
                                        if item.node.isDirectory {
                                            Task { await store.scanSpaceLens(url: item.node.url, push: true) }
                                        } else {
                                            MacActions.revealInFinder(item.node.url)
                                        }
                                    }
                                    .help("\(item.node.name) — \(ByteFormat.string(from: item.node.sizeBytes))")
                                    .animation(.easeOut(duration: 0.14), value: isHovered)
                            }
                        }
                        .overlay(alignment: .bottomLeading) {
                            if let hoveredID,
                               let item = rects.first(where: { $0.id == hoveredID }) {
                                HStack(spacing: 8) {
                                    Image(systemName: item.node.isDirectory ? "folder.fill" : "doc.fill")
                                        .foregroundStyle(.blue)
                                    Text(item.node.name)
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                    Text("· \(ByteFormat.string(from: item.node.sizeBytes))")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .appleGlassCapsule()
                                .padding(10)
                                .allowsHitTesting(false)
                                .transition(.opacity)
                            }
                        }
                    }
                    .padding(16)
                    .frame(minWidth: 380)

                    // Sorted Sidebar List
                    List(current.children) { child in
                        HStack(spacing: 10) {
                            Image(systemName: child.isDirectory ? "folder.fill" : "doc")
                                .foregroundStyle(child.isDirectory ? .blue : .secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(child.name)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                Text(child.isDirectory ? "\(child.itemCount) items" : "File")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Text(ByteFormat.compact(from: child.sizeBytes))
                                .font(.callout)
                                .monospacedDigit()
                            Button {
                                MacActions.revealInFinder(child.url)
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                            .buttonStyle(.borderless)
                            Button(role: .destructive) {
                                Task { await store.removeSpaceLensNode(child) }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if child.isDirectory {
                                Task { await store.scanSpaceLens(url: child.url, push: true) }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .listStyle(.inset)
                    .frame(minWidth: 250, idealWidth: 290, maxWidth: 360)
                }
            } else {
                NativeEmptyStateView(
                    systemImage: "internaldrive",
                    title: "Inspect Disk Usage",
                    message: "Visualize which folders and files take up the most space on your Mac.",
                    buttonTitle: "Scan Home Folder",
                    action: { Task { await store.scanSpaceLens(url: FileManager.default.homeDirectoryForCurrentUser, push: false) } }
                )
            }
        }
        .task {
            if store.spaceLensPhase == .idle {
                await store.scanSpaceLens(url: FileManager.default.homeDirectoryForCurrentUser, push: false)
            }
        }
    }
}
