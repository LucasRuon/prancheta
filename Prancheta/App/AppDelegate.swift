import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Modo linha de comando: exporta ou importa um backup e sai.
        if runCommandLineIfRequested() { return }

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

    /// Prancheta --exportar arquivo.zip [--com-sensiveis]
    /// Prancheta --importar arquivo.zip
    private func runCommandLineIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        func value(after flag: String) -> URL? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return URL(fileURLWithPath: arguments[index + 1])
        }

        if let destination = value(after: "--exportar") {
            Task {
                do {
                    let result = try await BackupService.export(to: destination,
                                                                includeSensitive: arguments.contains("--com-sensiveis"))
                    print("Exportados \(result.itemCount) itens (\(result.bytes) bytes); \(result.skippedSensitive) sensíveis de fora.")
                    exit(0)
                } catch {
                    print("Erro: \(error.localizedDescription)")
                    exit(1)
                }
            }
            return true
        }

        if let folder = value(after: "--capturar-telas") {
            ScreenshotRenderer.run(to: folder, wallpaper: value(after: "--papel-de-parede"))
            exit(0)
        }

        if let folder = value(after: "--capturar-boas-vindas") {
            WelcomeWindowController.shared.renderPages(to: folder)
            exit(0)
        }

        if arguments.contains("--medir-desempenho") {
            Benchmark.run()
            exit(0)
        }

        if let source = value(after: "--importar") {
            Task {
                do {
                    let result = try await BackupService.importBackup(from: source)
                    print("Importados \(result.added); já existiam \(result.alreadyPresent); fora do período \(result.outsideRetention); sensíveis de fora \(result.skippedSensitive).")
                    exit(0)
                } catch {
                    print("Erro: \(error.localizedDescription)")
                    exit(1)
                }
            }
            return true
        }
        return false
    }
}
