import SwiftUI
import AppKit

@main
struct MacAppCleanerApp: App {
    @State private var state = AppState()

    init() {
        // Ensure the app runs as a standard foreground GUI application when launched from CLI or .app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Mac App Cleaner") {
            ContentView(state: state)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1120, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("扫描") {
                Button("刷新当前页面") {
                    Task { await state.refreshCurrentSection() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
