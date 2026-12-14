import AppKit
import ApplicationServices

/// Põe um item na área de transferência e, se houver permissão, cola no app da frente.
enum PasteService {
    /// - Parameter plainText: `true` cola só o texto, sem negrito, cores, fontes...
    /// - Parameter moveToTop: `false` não mexe na ordem do histórico (usado pela Pilha).
    static func copy(_ item: ClipItem, plainText: Bool = false, moveToTop: Bool = true) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.kind {
        case .text, .link:
            pasteboard.setString(item.text, forType: .string)
            if !plainText {
                // O app de destino escolhe o formato mais rico que entende.
                if let rtf = item.rtfData { pasteboard.setData(rtf, forType: .rtf) }
                if let html = item.htmlData { pasteboard.setData(html, forType: .html) }
            }
        case .image:
            if let data = item.imageData, let image = NSImage(data: data) {
                pasteboard.writeObjects([image])
            }
        case .file:
            pasteboard.writeObjects(item.fileURLs.map { $0 as NSURL })
        }

        ClipboardMonitor.shared.markOwnChange()
        // Item usado sobe para o topo do histórico.
        if moveToTop { item.createdAt = .now }
    }

    /// Simular teclas em outro app exige a permissão de Acessibilidade
    /// (Ajustes do Sistema → Privacidade e Segurança → Acessibilidade).
    static var canPasteDirectly: Bool {
        AXIsProcessTrusted()
    }

    /// Mostra o pedido de permissão do sistema.
    static func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Simula ⌘V no app que está em primeiro plano.
    static func sendPasteShortcut() {
        StackController.shared.lastOwnPaste = .now // não é um ⌘V seu: a pilha não avança
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9 // tecla V

        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cgAnnotatedSessionEventTap)
        keyUp?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
