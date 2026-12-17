import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Load the history encryption key before any database access.
        _ = HistoryKey.current

        // Command-line mode: export or import a backup and exit.
        if runCommandLineIfRequested() { return }

        // History from earlier versions: encrypt any plaintext
        // before starting capture.
        Task { @MainActor in
            await HistoryEncryption.migrateIfNeeded()
            self.startApp()
        }
    }

    private func startApp() {
        ClipboardMonitor.shared.start()
        NSApp.servicesProvider = ServicesProvider.shared // Services → Save to Prancheta
        OCRService.shared.enqueuePending() // images that have not been read yet
        PanelController.shared.setup()
        // Global shortcut to open the shelf (default ⇧⌘V, changed in Settings → Shortcuts).
        HotKeyCenter.shared.reload()
        // First launch: welcome and initial setup.
        WelcomeWindowController.shared.showIfNeeded()
        UpdateChecker.shared.start()
        InstallChecker.runAfterLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        OCRService.shared.flush()
    }

    /// Prancheta --importar file.zip
    ///
    /// Commands that read history (--exportar, --capturar-telas,
    /// --medir-desempenho) only exist in development builds (Debug or
    /// with DEV_TOOLS). In the released app, any program could run them and
    /// take the decrypted history without going through the Keychain prompt.
    private func runCommandLineIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        func value(after flag: String) -> URL? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return URL(fileURLWithPath: arguments[index + 1])
        }

        #if DEBUG || DEV_TOOLS
        if let destination = value(after: "--exportar") {
            Task {
                do {
                    let result = try await BackupService.export(to: destination,
                                                                includeSensitive: arguments.contains("--com-sensiveis"))
                    print("Exported \(result.itemCount) items (\(result.bytes) bytes); \(result.skippedSensitive) sensitive left out.")
                    exit(0)
                } catch {
                    print("Error: \(error.localizedDescription)")
                    exit(1)
                }
            }
            return true
        }

        if let folder = value(after: "--capturar-telas") {
            ScreenshotRenderer.run(to: folder, wallpaper: value(after: "--papel-de-parede"))
            exit(0)
        }

        // Open and close the real shelf and check each animation frame; "first-open" does
        // only the first open of this process. Exits 0 when every check passes.
        if arguments.contains("--test-shelf-animation") {
            ShelfAnimationProbe.start(firstOpenOnly: arguments.contains("first-open"))
            return true
        }

        if arguments.contains("--medir-desempenho") {
            Benchmark.run()
            exit(0)
        }

        // Encrypt the database (as on normal launch) and exit. For testing with PRANCHETA_STORE_DIR.
        if arguments.contains("--cifrar-historico") {
            Task { @MainActor in
                let start = Date()
                await HistoryEncryption.migrateIfNeeded()
                print("History encrypted in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
                exit(0)
            }
            return true
        }
        #endif

        if let folder = value(after: "--capturar-boas-vindas") {
            WelcomeWindowController.shared.renderPages(to: folder)
            exit(0)
        }

        if let source = value(after: "--importar") {
            Task {
                do {
                    let result = try await BackupService.importBackup(from: source)
                    print("Imported \(result.added); already present \(result.alreadyPresent); outside the period \(result.outsideRetention); sensitive left out \(result.skippedSensitive).")
                    exit(0)
                } catch {
                    print("Error: \(error.localizedDescription)")
                    exit(1)
                }
            }
            return true
        }
        return false
    }
}
