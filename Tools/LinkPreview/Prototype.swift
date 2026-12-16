import AppKit
import CryptoKit
import SwiftData
import SwiftUI
import WebKit

// Este executável não abre as Chaves, o banco ou o monitor da Prancheta.
enum HistoryKey {
    nonisolated static let current = SymmetricKey(size: .bits256)
}

enum Persistence {
    static let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    static let container = try! ModelContainer(for: ClipItem.self, Pinboard.self,
                                               configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    static func totalAttachmentBytes() -> Int { -1 } // Sem SQLite: usar a soma em memória.
}

struct Sample {
    let title: String
    let url: URL

    init(_ title: String, _ address: String) {
        self.title = title
        url = URL(string: address)!
    }

    static let all = [
        Sample("Artigo • MDN", "https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/video"),
        Sample("Imagem • W3C", "https://www.w3.org/Icons/w3c_home.png"),
        Sample("PDF • W3C", "https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf"),
        Sample("MP4 • MDN", "https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4"),
        Sample("YouTube • Blender", "https://www.youtube.com/watch?v=aqz-KE-bpKQ"),
        Sample("Reels • NASA", "https://www.instagram.com/reel/CuiCGfApPGG/"),
        Sample("TikTok • Exemplo oficial", "https://www.tiktok.com/@scout2015/video/6718335390845095173"),
    ]

    func makeItem() -> ClipItem {
        let item = ClipItem(kind: .link, text: url.absoluteString, sourceAppBundleID: nil, sourceAppName: "Teste")
        item.linkTitle = title
        item.linkPreviewLoaded = true
        return item
    }
}

@main
final class Prototype: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?

    static func main() {
        let testing = CommandLine.arguments.contains("--test")
        let probing = CommandLine.arguments.contains("--probe")
        if !testing, !probing, CGMainDisplayID() == kCGNullDirectDisplay {
            print("Sem monitor gráfico. Execute no Terminal de uma sessão gráfica do Mac.")
            exit(2)
        }
        let app = NSApplication.shared
        AppSettings.registerDefaults()
        if testing || probing {
            app.setActivationPolicy(.accessory)
            Task { @MainActor in
                if testing { await checkPrototype() } else { await probeWebKit() }
            }
            app.run()
            return
        }
        print("Iniciando Prancheta Prévia…")
        let prototype = Prototype()
        app.delegate = prototype
        app.setActivationPolicy(.regular)
        withExtendedLifetime(prototype) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 240),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Prancheta Prévia"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: Launcher())
        window.center()
        self.window = window
        showLauncher()
    }

    private func showLauncher() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        print("Janela Prancheta Prévia aberta. Clique em “Abrir barra de teste”.")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showLauncher()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        PanelController.shared.hide(animated: false)
        NSApp.terminate(nil)
    }
}

private struct Launcher: View {
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 16) {
            Label("Prévia de links", systemImage: "link")
                .font(.title.bold())
            Text("São sete exemplos, sem usar seu histórico. Na barra, aperte Espaço para abrir a prévia e use ← e → para trocar de link.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Abrir barra de teste", action: openShelf)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            if let problem { Text(problem).foregroundStyle(.red) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func openShelf() {
        let controller = PanelController.shared
        if controller.panelForBenchmark == nil {
            do {
                try Prototype.prepareShelf()
            } catch {
                problem = error.localizedDescription
                return
            }
        }
        controller.show()
        print("Barra visível: \(controller.isShown). Espaço: prévia • ← →: trocar • Esc: fechar.")
    }
}

extension Prototype {
    static func prepareShelf() throws {
        let context = Persistence.container.mainContext
        for sample in Sample.all.reversed() {
            context.insert(sample.makeItem())
        }
        try context.save()
        PanelController.shared.setup()
    }
}
