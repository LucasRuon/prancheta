import SwiftUI

@main
struct PranchetaApp: App {
    // AppDelegate starts the monitor, panel and shortcut when the app launches.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private let monitor = ClipboardMonitor.shared

    init() {
        // Bring over history and settings from when the app was called MeuPaste.
        LegacyMigration.run()
        // Register default settings before any screen reads them.
        AppSettings.registerDefaults()
    }

    var body: some Scene {
        // Menu bar icon (changes to "pause" while capture is paused).
        // The app stays out of the Dock because of the LSUIElement key.
        MenuBarExtra("Prancheta", systemImage: monitor.isPaused ? "pause.circle" : "clipboard") {
            Button("Open History") { PanelController.shared.show() }
            Button("Settings…") { SettingsWindowController.shared.show() }
                .keyboardShortcut(",")
            if StackController.shared.isActive {
                Button("Close Stack") { StackController.shared.toggle() }
            } else {
                Button("Open Stack") { StackController.shared.toggle() }
            }
            PauseMenu()
            if let release = UpdateChecker.shared.available {
                Divider()
                Button("Download Version \(release.version.description)…") { NSWorkspace.shared.open(release.page) }
            }
            if !PasteService.canPasteDirectly {
                Divider()
                Button("Allow Direct Paste…") { PasteService.requestPermission() }
            }
            Divider()
            Button("Check for Updates…") { UpdateChecker.shared.checkAndReport() }
            Button("Quit Prancheta") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
