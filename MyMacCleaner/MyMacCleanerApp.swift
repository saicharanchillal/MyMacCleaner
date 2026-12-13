import SwiftUI

@main
struct MyMacCleanerApp: App {
    @State private var store = PureMacStore()

    var body: some Scene {
        WindowGroup("MyMacCleaner", id: "main") {
            ContentView(store: store)
                .frame(minWidth: 980, minHeight: 660)
        }
        #if os(macOS)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    withAnimation(.snappy) {
                        store.selectedModule = .settings
                    }
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .appInfo) {
                Button("Run Smart Care Scan") {
                    store.selectedModule = .smartCare
                    Task { await store.runSmartCareScan() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
        #endif

        #if os(macOS)
        MenuBarExtra("MyMacCleaner", systemImage: "gauge.with.dots.needle.67percent") {
            MenuBarMonitorView(store: store)
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}
