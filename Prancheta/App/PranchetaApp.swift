import SwiftUI

@main
struct PranchetaApp: App {
    // O AppDelegate liga o monitor, o painel e o atalho quando o app abre.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private let monitor = ClipboardMonitor.shared

    init() {
        // Traz histórico e configurações de quando o app se chamava MeuPaste.
        LegacyMigration.run()
        // Valores de fábrica das configurações, antes de qualquer tela ler.
        AppSettings.registerDefaults()
    }

    var body: some Scene {
        // Ícone na barra de menus (vira "pausa" quando a captura está pausada).
        // O app não aparece no Dock por causa da chave LSUIElement.
        MenuBarExtra("Prancheta", systemImage: monitor.isPaused ? "pause.circle" : "clipboard") {
            Button("Abrir Histórico") { PanelController.shared.show() }
            Button("Configurações…") { SettingsWindowController.shared.show() }
                .keyboardShortcut(",")
            Button(StackController.shared.isActive ? "Fechar Pilha" : "Abrir Pilha") {
                StackController.shared.toggle()
            }
            PauseMenu()
            if let release = UpdateChecker.shared.available {
                Divider()
                Button("Baixar a Versão \(release.version.description)…") { NSWorkspace.shared.open(release.page) }
            }
            if !PasteService.canPasteDirectly {
                Divider()
                Button("Permitir Colar Direto…") { PasteService.requestPermission() }
            }
            Divider()
            Button("Verificar Atualizações…") { UpdateChecker.shared.checkAndReport() }
            Button("Sair da Prancheta") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
