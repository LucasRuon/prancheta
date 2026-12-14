import SwiftUI

@main
struct MeuPasteApp: App {
    // O AppDelegate liga o monitor, o painel e o atalho quando o app abre.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private let monitor = ClipboardMonitor.shared

    init() {
        // Valores de fábrica das configurações, antes de qualquer tela ler.
        AppSettings.registerDefaults()
    }

    var body: some Scene {
        // Ícone na barra de menus (vira "pausa" quando a captura está pausada).
        // O app não aparece no Dock por causa da chave LSUIElement.
        MenuBarExtra("MeuPaste", systemImage: monitor.isPaused ? "pause.circle" : "doc.on.clipboard") {
            Button("Abrir Histórico") { PanelController.shared.show() }
            Button("Configurações…") { SettingsWindowController.shared.show() }
                .keyboardShortcut(",")
            Button(StackController.shared.isActive ? "Fechar Pilha" : "Abrir Pilha") {
                StackController.shared.toggle()
            }
            PauseMenu()
            if !PasteService.canPasteDirectly {
                Divider()
                Button("Permitir Colar Direto…") { PasteService.requestPermission() }
            }
            Divider()
            Button("Sair do MeuPaste") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
