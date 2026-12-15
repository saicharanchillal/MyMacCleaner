import SwiftUI

struct ProtectionView: View {
    @Bindable var store: MacBurnishStore
    @State private var activeTab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("View", selection: $activeTab) {
                    Text("Security (\(store.threatFindings.count))").tag(0)
                    Text("Privacy Traces (\(store.privacyTraces.count))").tag(1)
                    Text("Permissions").tag(2)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            if case .scanning(let progress, let status) = store.protectionPhase {
                VStack(spacing: 14) {
                    ProgressView(value: progress)
                        .frame(maxWidth: 300)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch activeTab {
                case 0: securityTab
                case 1: privacyTab
                default: permissionsTab
                }
            }
        }
        .task {
            if store.protectionPhase == .idle {
                await store.scanProtection()
            }
        }
    }

    private var securityTab: some View {
        VStack(spacing: 0) {
            if store.threatFindings.isEmpty {
                VStack(spacing: 20) {
                    Spacer()
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(.green)

                    VStack(spacing: 6) {
                        Text("No Suspicious Items Found")
                            .font(.title2.weight(.semibold))
                        Text("Heuristic inspection of LaunchAgents and LaunchDaemons found nothing requiring review.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)
                    }

                    if let scanDate = store.protectionLastScanDate {
                        let fdaOK = MacActions.checkFullDiskAccess()
                        HStack(spacing: 16) {
                            Label("\(store.protectionScannedPlistCount) startup items checked", systemImage: "checklist")
                            Label("\(store.protectionCheckedBrowsers) browser locations", systemImage: "globe")
                            Label(
                                fdaOK ? "Full Disk Access: On" : "Full Disk Access: Limited",
                                systemImage: fdaOK ? "lock.open.fill" : "lock.fill"
                            )
                            .foregroundStyle(fdaOK ? Color.green : Color.orange)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .appleGlassSurface(cornerRadius: 12)

                        Text("Last scanned \(ByteFormat.relativeDate(scanDate))")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    Button {
                        Task { await store.scanProtection() }
                    } label: {
                        Label("Scan Again", systemImage: "arrow.clockwise")
                    }
                    .appleGlassButton(prominent: true)
                    .controlSize(.large)
                    Spacer()
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(store.threatFindings) { item in
                        if let idx = store.threatFindings.firstIndex(where: { $0.id == item.id }) {
                            HStack(spacing: 12) {
                                Toggle("", isOn: $store.threatFindings[idx].isSelected)
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.name)
                                            .font(.callout.weight(.medium))
                                        StatusPill(text: item.severity.rawValue, color: item.severity.color)
                                        StatusPill(text: item.category, color: .secondary)
                                    }
                                    Text(item.reason)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(item.url.path)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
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
                }
                .listStyle(.inset)

                Divider()

                let selectedCount = store.threatFindings.filter(\.isSelected).count
                HStack {
                    Text("\(selectedCount) \(selectedCount == 1 ? "item" : "items") selected")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(role: .destructive) {
                        Task { await store.removeSelectedThreats() }
                    } label: {
                        Label("Remove Selected", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .tint(.red)
                    .disabled(selectedCount == 0)
                }
                .floatingGlassBar()
            }
        }
    }

    private var privacyTab: some View {
        VStack(spacing: 0) {
            if store.privacyTraces.isEmpty {
                NativeEmptyStateView(
                    systemImage: "hand.raised",
                    title: "No Browser Traces Found",
                    message: "Detected caches and Service Worker data from Safari, Chrome, Arc, Brave, Edge, and Firefox appear here."
                )
            } else {
                List {
                    ForEach(store.privacyTraces) { item in
                        if let idx = store.privacyTraces.firstIndex(where: { $0.id == item.id }) {
                            HStack(spacing: 12) {
                                Toggle("", isOn: $store.privacyTraces[idx].isSelected)
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.browserName)
                                            .font(.callout.weight(.medium))
                                        StatusPill(text: item.traceKind, color: .secondary)
                                    }
                                    Text(item.url.path)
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
                            .padding(.vertical, 3)
                        }
                    }
                }
                .listStyle(.inset)

                Divider()

                let selectedBytes = store.privacyTraces.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
                HStack {
                    Text("\(store.privacyTraces.filter(\.isSelected).count) selected")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        Task { await store.removeSelectedPrivacyTraces() }
                    } label: {
                        Label("Clear \(ByteFormat.compact(from: selectedBytes))", systemImage: "trash")
                    }
                    .appleGlassButton(prominent: true)
                    .disabled(selectedBytes == 0)
                }
                .floatingGlassBar()
            }
        }
    }

    private var permissionsTab: some View {
        let links: [(String, String, String, Color, String)] = [
            ("Full Disk Access", "Review apps with access to Mail, Safari, and system data.", "externaldrive.badge.checkmark", .blue, "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"),
            ("Camera", "Apps permitted to use your Mac camera.", "video", .green, "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"),
            ("Microphone", "Apps permitted to record audio.", "mic", .orange, "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"),
            ("Screen Recording", "Apps allowed to capture your display.", "rectangle.dashed.badge.record", .indigo, "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"),
            ("Location Services", "Apps requesting your current location.", "location", .blue, "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices"),
            ("Automation", "Apps allowed to control other apps via Apple Events.", "applescript", .gray, "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
        ]
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                ForEach(links, id: \.0) { title, desc, icon, tint, urlString in
                    HStack(alignment: .top, spacing: 12) {
                        SidebarSymbolIcon(systemImage: icon, tint: tint, size: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title).font(.callout.weight(.semibold))
                            Text(desc).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Open") {
                            MacActions.openURL(urlString)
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
}
