import SwiftUI

struct SidebarView: View {
    @Bindable var store: MacBurnishStore

    var body: some View {
        List(selection: Binding(
            get: { store.selectedModule },
            set: { newValue in
                if let newValue {
                    withAnimation(.snappy(duration: 0.2)) {
                        store.selectedModule = newValue
                    }
                }
            }
        )) {
            ForEach(SidebarSection.allCases) { section in
                if section == .overview {
                    ForEach(NavigationModule.modules(in: section)) { module in
                        sidebarRow(module)
                            .tag(module)
                    }
                } else {
                    Section(section.rawValue) {
                        ForEach(NavigationModule.modules(in: section)) { module in
                            sidebarRow(module)
                                .tag(module)
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 10) {
                PrecisionRingGauge(
                    progress: Double(store.monitor.healthScore) / 100.0,
                    lineWidth: 2.5,
                    tint: healthColor,
                    size: 26
                ) {
                    AnyView(
                        Text("\(store.monitor.healthScore)")
                            .font(.system(size: 9, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    )
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("System Health")
                        .font(.caption.weight(.medium))
                    Text("\(ByteFormat.compact(from: store.monitor.diskFreeBytes)) available")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .appleGlassSurface(cornerRadius: 12)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
        }
    }

    private var healthColor: Color {
        if store.monitor.healthScore >= 80 { return .green }
        if store.monitor.healthScore >= 60 { return .orange }
        return .red
    }

    private func sidebarRow(_ module: NavigationModule) -> some View {
        Label {
            HStack {
                Text(module.rawValue)
                Spacer()
                if let badgeText = badge(for: module) {
                    Text(badgeText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
        } icon: {
            SidebarSymbolIcon(systemImage: module.systemImage, tint: module.primaryAccent, size: 20)
        }
    }

    private func badge(for module: NavigationModule) -> String? {
        switch module {
        case .cleanup:
            let total = store.cleanupTotalBytes + store.purgeTotalBytes
            return total > 0 ? ByteFormat.compact(from: total) : nil
        case .protection:
            return store.threatFindings.isEmpty ? nil : "\(store.threatFindings.count)"
        case .applications:
            return store.homebrewUpdates.isEmpty ? nil : "\(store.homebrewUpdates.count)"
        default:
            return nil
        }
    }
}
