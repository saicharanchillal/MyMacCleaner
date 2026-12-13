import SwiftUI
#if os(macOS)
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var lightIcon: NSImage?
    private var darkIcon: NSImage?
    private var appearanceObservation: NSKeyValueObservation?
    private var themeObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let lightURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") {
            lightIcon = NSImage(contentsOf: lightURL)
        }
        if let darkURL = Bundle.main.url(forResource: "AppIconDark", withExtension: "icns") {
            darkIcon = NSImage(contentsOf: darkURL)
        }

        updateApplicationIcon()

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { _, _ in
            Task { @MainActor in
                (NSApp.delegate as? AppDelegate)?.updateApplicationIcon()
            }
        }

        themeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                (NSApp.delegate as? AppDelegate)?.updateApplicationIcon()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        appearanceObservation?.invalidate()
        appearanceObservation = nil
        if let themeObserver {
            DistributedNotificationCenter.default().removeObserver(themeObserver)
            self.themeObserver = nil
        }
    }

    private func updateApplicationIcon() {
        let match = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        let isDark = (match == .darkAqua)
        if let icon = isDark ? (darkIcon ?? lightIcon) : lightIcon {
            NSApp.applicationIconImage = icon
        }
    }
}
#endif

@main
struct MyMacCleanerApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif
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
