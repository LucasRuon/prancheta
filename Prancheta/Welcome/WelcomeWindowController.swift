import AppKit
import Observation
import SwiftUI

/// Janela de boas-vindas: aparece na primeira abertura e pode ser reaberta
/// pelo menu ⋯ → "Boas-vindas e Dicas".
@Observable
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    static let shared = WelcomeWindowController()

    /// Ficou `true` quando o usuário abriu a barra pelo atalho com a janela aberta.
    var triedShortcut = false

    @ObservationIgnored private var window: NSWindow?
    private static let shownKey = "welcomeShown"

    /// Mostra só se ainda não foi vista.
    func showIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: Self.shownKey) else { return }
        show()
    }

    func show() {
        PanelController.shared.hide(animated: false)
        triedShortcut = false

        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 520),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered, defer: false
            )
            window.title = String(localized: "Welcome to Prancheta")
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: WelcomeView(controller: self))
            window.center()
            self.window = window
        }

        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// "Começar a usar".
    func finish() {
        window?.close()
    }

    /// Fechar pelo botão vermelho também conta como visto.
    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: Self.shownKey)
    }

    /// Salva as três páginas como imagem, sem mostrar nada na tela
    /// (`Prancheta --capturar-boas-vindas <pasta>`), para conferir o visual.
    func renderPages(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (page, dark) in [(0, false), (1, false), (2, false), (0, true), (1, true), (2, true)] {
            let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 620, height: 520),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = NSHostingView(rootView: WelcomeView(controller: self, initialPage: page))
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?
                .write(to: folder.appending(path: "boas-vindas-\(page + 1)\(dark ? "-escuro" : "").png"))
        }
    }

    /// Chamado pela barra ao abrir: marca o passo "Experimente o atalho".
    func noteShortcutUsed() {
        if window?.isVisible == true { triedShortcut = true }
    }
}
