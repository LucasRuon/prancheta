import AppKit
import SwiftUI

/// Desenha as telas do app em janelas invisíveis e salva como imagem, para o
/// README: `PRANCHETA_STORE_DIR=<banco de demonstração> Prancheta --capturar-telas <pasta>`.
/// Nada aparece na tela de quem roda.
enum ScreenshotRenderer {
    /// Com `true`, o fundo de vidro vira uma cor sólida translúcida (o efeito
    /// de vidro do macOS não aparece numa captura fora da tela).
    static var isCapturing = false

    static func run(to folder: URL, wallpaper: URL?) {
        isCapturing = true
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        // Barra de histórico sobre um papel de parede, como no uso real.
        let controller = PanelController.shared
        controller.setup()
        controller.state.canPasteDirectly = true
        controller.state.targetAppName = "Notas"
        controller.state.prepareForShow()
        let wallpaperImage = wallpaper.flatMap { NSImage(contentsOf: $0) }
        let shelf = ShelfView(state: controller.state, controller: controller)
            .modelContainer(Persistence.container)
            .frame(height: PanelController.panelHeight)
            .padding(10)
            .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
            .frame(width: 1480, height: 600, alignment: .bottom)
            .background {
                // Fundo como camada de trás: não muda o tamanho do quadro.
                if let wallpaperImage {
                    Image(nsImage: wallpaperImage).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [.orange, .pink], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipped()
        save(shelf, size: NSSize(width: 1480, height: 520), dark: true, to: folder.appending(path: "barra.png"))

        // Janela de boas-vindas (páginas 1 e 2).
        for page in 0..<2 {
            let view = WelcomeView(controller: WelcomeWindowController.shared, initialPage: page)
            save(view, size: NSSize(width: 620, height: 520), dark: false,
                 to: folder.appending(path: "boas-vindas-\(page + 1).png"))
        }

        // Configurações → Privacidade.
        let privacy = PrivacySettingsView().frame(width: 520, height: 620)
        save(privacy, size: NSSize(width: 520, height: 620), dark: true, to: folder.appending(path: "privacidade.png"))
    }

    private static func save(_ view: some View, size: NSSize, dark: Bool, to url: URL) {
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.backgroundColor = dark ? NSColor(white: 0.12, alpha: 1) : .windowBackgroundColor
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        // Dá tempo para miniaturas, ícones e textos carregarem.
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
        hosting.layoutSubtreeIfNeeded()
        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// Fundo dos painéis: vidro do macOS no uso normal, cor sólida nas capturas.
struct PanelBackground: View {
    var body: some View {
        if ScreenshotRenderer.isCapturing {
            Color(white: 0.14).opacity(0.94)
        } else {
            VisualEffectBackground()
        }
    }
}
