import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // A chave que cifra o histórico vem antes de qualquer acesso ao banco.
        _ = HistoryKey.current

        // Modo linha de comando: exporta ou importa um backup e sai.
        if runCommandLineIfRequested() { return }

        // Histórico de versões anteriores: cifra o que estava em texto puro
        // antes de começar a capturar.
        Task { @MainActor in
            await HistoryEncryption.migrateIfNeeded()
            self.startApp()
        }
    }

    private func startApp() {
        ClipboardMonitor.shared.start()
        NSApp.servicesProvider = ServicesProvider.shared // Serviços → Salvar na Prancheta
        OCRService.shared.enqueuePending() // imagens que ainda não foram lidas
        PanelController.shared.setup()
        // Atalho global de abrir a barra (padrão ⇧⌘V, muda em Configurações → Atalhos).
        HotKeyCenter.shared.reload()
        // Primeira abertura: boas-vindas e configuração inicial.
        WelcomeWindowController.shared.showIfNeeded()
        UpdateChecker.shared.start()
        InstallChecker.runAfterLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        OCRService.shared.flush()
    }

    /// Prancheta --importar arquivo.zip
    ///
    /// Os comandos que leem o histórico (--exportar, --capturar-telas,
    /// --medir-desempenho) só existem em builds de desenvolvimento (Debug ou
    /// com DEV_TOOLS). No app publicado, qualquer programa poderia rodá-los e
    /// levar o histórico decifrado, sem passar pelo aviso das Chaves.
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

        if arguments.contains("--medir-desempenho") {
            Benchmark.run()
            exit(0)
        }

        // Cifra o banco (como na abertura normal) e sai. Para testar com PRANCHETA_STORE_DIR.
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
