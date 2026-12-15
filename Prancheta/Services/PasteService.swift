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

    /// Vários itens de uma vez, na ordem dada.
    /// - Textos e links viram um texto só, um por linha (sem formatação).
    /// - Imagens e arquivos vão como itens próprios, para Finder, Mail e Slack
    ///   receberem todos.
    static func copy(_ items: [ClipItem]) {
        guard items.count > 1 else {
            if let item = items.first { copy(item) }
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(pasteboardWriters(for: items))
        ClipboardMonitor.shared.markOwnChange()
    }

    static func pasteboardWriters(for items: [ClipItem]) -> [NSPasteboardWriting] {
        var writers: [NSPasteboardWriting] = []
        let lines = items.filter { $0.kind == .text || $0.kind == .link }.map(\.text)
        if !lines.isEmpty { writers.append(lines.joined(separator: "\n") as NSString) }
        for item in items where item.kind == .image {
            if let data = item.imageData, let image = NSImage(data: data) { writers.append(image) }
        }
        for item in items where item.kind == .file { writers += item.fileURLs.map { $0 as NSURL } }
        return writers
    }

    /// Simular teclas em outro app exige a permissão de Acessibilidade
    /// (Ajustes do Sistema → Privacidade e Segurança → Acessibilidade).
    static var canPasteDirectly: Bool {
        let trusted = AXIsProcessTrusted()
        if trusted { AccessibilityPermission.rememberGranted() }
        return trusted
    }

    /// Mostra o pedido de permissão do sistema (ou o aviso de permissão desatualizada).
    /// - Parameter automatic: `true` quando veio de uma tentativa de colar; o pedido
    ///   aparece só uma vez por abertura do app.
    static func requestPermission(automatic: Bool = false) {
        AccessibilityPermission.request(automatic: automatic)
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
