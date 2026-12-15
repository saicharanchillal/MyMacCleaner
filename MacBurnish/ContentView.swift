import SwiftUI

struct ContentView: View {
    @Bindable var store: MacBurnishStore

    var body: some View {
        ZStack {
            NavigationSplitView {
                SidebarView(store: store)
                    .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 270)
            } detail: {
                ZStack {
                    detailContent
                        .id(store.selectedModule)
                        .transition(.opacity)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(nsColor: .windowBackgroundColor))
                        .animation(.easeOut(duration: 0.16), value: store.selectedModule)

                    // Native Liquid Glass toast feedback banner centered over the detail pane
                    if let message = store.toastMessage {
                        VStack {
                            HStack(spacing: 8) {
                                Image(systemName: store.toastStyle.systemImage)
                                    .foregroundStyle(store.toastStyle.color)
                                Text(message)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(2)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .appleGlassCapsule()
                            .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
                            .padding(.top, 10)
                            .padding(.horizontal, 24)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            Spacer()
                        }
                        .allowsHitTesting(false)
                        .animation(.snappy(duration: 0.28), value: store.toastMessage)
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
            .navigationTitle(store.selectedModule.rawValue)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    EmptyView()
                }
                ToolbarItem(placement: .primaryAction) {
                    toolbarActionButton
                }
            }

            // Clean Display Mode overlay
            if store.isKeyboardLockActive {
                ZStack {
                    Color.black.opacity(0.96).ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "lock.display")
                            .font(.system(size: 48, weight: .light))
                            .foregroundStyle(.white.opacity(0.9))
                        Text("Clean Mode Active")
                            .font(.title.weight(.semibold))
                            .foregroundStyle(.white)
                        Text("Safely wipe your display and keyboard. Click below when finished.")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.68))
                        Button("Unlock Display") {
                            withAnimation(.smooth) {
                                store.isKeyboardLockActive = false
                            }
                        }
                        .appleGlassButton(prominent: true)
                        .controlSize(.large)
                        .padding(.top, 8)
                    }
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private var toolbarActionButton: some View {
        switch store.selectedModule {
        case .smartCare:
            Button {
                Task { await store.runSmartCareScan() }
            } label: {
                Label(store.smartCarePhase.isBusy ? "Scanning…" : "Scan", systemImage: "arrow.clockwise")
            }
            .disabled(store.smartCarePhase.isBusy)
        case .cleanup:
            Button {
                Task { await store.scanCleanup() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(store.cleanupPhase.isBusy)
        case .protection:
            Button {
                Task { await store.scanProtection() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(store.protectionPhase.isBusy)
        case .performance:
            Button {
                store.monitor.sample()
                Task { await store.loadLoginItems() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
        case .applications:
            Button {
                Task { await store.scanApplications() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(store.appsPhase.isBusy)
        case .myClutter:
            Button {
                Task { await store.scanClutter() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(store.clutterPhase.isBusy)
        case .spaceLens:
            Button {
                let target = store.currentSpaceNode?.url ?? FileManager.default.homeDirectoryForCurrentUser
                Task { await store.scanSpaceLens(url: target, push: false) }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(store.spaceLensPhase.isBusy)
        case .cloudCleanup:
            Button {
                Task { await store.scanCloud() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(store.cloudPhase.isBusy)
        case .myTools, .settings:
            EmptyView()
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch store.selectedModule {
        case .smartCare:
            SmartCareView(store: store)
        case .cleanup:
            CleanupView(store: store)
        case .protection:
            ProtectionView(store: store)
        case .performance:
            PerformanceView(store: store)
        case .applications:
            ApplicationsView(store: store)
        case .myClutter:
            MyClutterView(store: store)
        case .spaceLens:
            SpaceLensView(store: store)
        case .cloudCleanup:
            CloudCleanupView(store: store)
        case .myTools:
            MyToolsView(store: store)
        case .settings:
            MacBurnishSettingsView(store: store)
        }
    }
}

#Preview {
    ContentView(store: MacBurnishStore())
        .frame(width: 1120, height: 740)
}
