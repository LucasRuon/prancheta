import AppKit
import Observation
import SwiftData
import SwiftUI

/// Pilha: uma fila de itens para colar em sequência.
///
/// Com a pilha ativa, cada cópia entra no fim da fila e a área de transferência
/// fica sempre com o primeiro da fila. Cada ⌘V em qualquer app cola esse
/// primeiro; logo depois a pilha avança e põe o próximo no lugar.
@Observable
final class StackController {
    static let shared = StackController()

    private(set) var isActive = false
    /// Itens na ordem em que serão colados.
    private(set) var queue: [UUID] = []
    private(set) var canWatchPaste = false

    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var keyMonitor: Any?
    /// Momento do último ⌘V simulado pela própria Prancheta (para não avançar a pilha por engano).
    @ObservationIgnored var lastOwnPaste = Date.distantPast

    private var context: ModelContext { Persistence.container.mainContext }

    // MARK: - Ligar e desligar

    func toggle() {
        isActive ? deactivate() : activate()
    }

    func activate() {
        guard !isActive else { return }
        isActive = true
        canWatchPaste = PasteService.canPasteDirectly
        if !canWatchPaste { PasteService.requestPermission(automatic: true) }
        startWatchingPaste()
        showPanel()
    }

    func deactivate() {
        isActive = false
        queue.removeAll()
        stopWatchingPaste()
        panel?.orderOut(nil)
    }

    // MARK: - Fila

    /// Coloca um item no fim da fila (ativando a pilha, se preciso).
    func add(_ item: ClipItem) {
        if !isActive { activate() }
        guard !queue.contains(item.uuid) else { return }
        queue.append(item.uuid)
        loadHead()
        layoutPanel()
    }

    func remove(_ uuid: UUID) {
        let wasHead = queue.first == uuid
        queue.removeAll { $0 == uuid }
        if wasHead { loadHead() }
        layoutPanel()
    }

    func clear() {
        queue.removeAll()
        layoutPanel()
    }

    /// Itens da fila que ainda existem (algum pode ter sido apagado do histórico).
    func items() -> [ClipItem] {
        guard !queue.isEmpty else { return [] }
        let ids = queue
        let descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { ids.contains($0.uuid) })
        let found = (try? context.fetch(descriptor)) ?? []
        let byID = Dictionary(uniqueKeysWithValues: found.map { ($0.uuid, $0) })
        return queue.compactMap { byID[$0] }
    }

    /// Põe o primeiro da fila na área de transferência.
    private func loadHead() {
        guard let head = items().first else { return }
        PasteService.copy(head, moveToTop: false)
    }

    /// Depois de um ⌘V: tira o primeiro e carrega o próximo. Acabou a fila, fecha.
    private func advance() {
        guard isActive, !queue.isEmpty else { return }
        queue.removeFirst()
        if queue.isEmpty {
            deactivate()
            SoundEffects.play()
        } else {
            loadHead()
            layoutPanel()
        }
    }

    // MARK: - Perceber o ⌘V nos outros apps

    /// Um monitor global só observa as teclas (não muda nada). Exige a
    /// permissão de Acessibilidade.
    private func startWatchingPaste() {
        stopWatchingPaste()
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(Shortcut.relevantFlags)
            guard event.keyCode == 9, flags.contains(.command), !flags.contains(.control) else { return }
            MainActor.assumeIsolated {
                guard let self, Date.now.timeIntervalSince(self.lastOwnPaste) > 0.5 else { return }
                // Espera o app de destino ler a área de transferência antes de trocar.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.advance() }
            }
        }
    }

    private func stopWatchingPaste() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    // MARK: - Janela

    private static let width: CGFloat = 290
    static let rowHeight: CGFloat = 36
    static let maxVisibleRows = 7

    private func showPanel() {
        if panel == nil {
            let panel = StackPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 160),
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.hidesOnDeactivate = false
            panel.appearance = NSAppearance(named: .darkAqua)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            let hosting = FirstMouseHostingView(rootView: StackView(controller: self))
            hosting.sizingOptions = []
            panel.contentView = hosting
            self.panel = panel
        }
        panel?.sharingType = AppSettings.showDuringScreenSharing ? .readOnly : .none
        layoutPanel()
        panel?.orderFront(nil)
    }

    /// Altura conforme a quantidade de itens, presa no canto superior direito.
    private func layoutPanel() {
        guard let panel else { return }
        let height = preferredHeight

        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let frame = NSRect(x: screen.visibleFrame.maxX - Self.width - 16,
                           y: screen.visibleFrame.maxY - height - 12,
                           width: Self.width, height: height)
        panel.setFrame(frame, display: true, animate: panel.isVisible)
    }

    /// A separate controller holding `items`, only to draw the Stack in screenshots
    /// (`--capturar-telas`): it watches no keys and shows no window.
    static func preview(of items: [ClipItem]) -> StackController {
        let controller = StackController()
        controller.queue = items.map(\.uuid)
        controller.canWatchPaste = true
        return controller
    }

    /// The window height for the current queue (the same sum `layoutPanel` uses).
    var preferredHeight: CGFloat {
        let rows = min(queue.count, Self.maxVisibleRows)
        let body: CGFloat = rows == 0 ? 64 : CGFloat(rows) * Self.rowHeight + 8
        let warning: CGFloat = canWatchPaste ? 0 : 58
        return 44 + body + 30 + warning
    }

    func recheckPermission() {
        canWatchPaste = PasteService.canPasteDirectly
        if canWatchPaste { startWatchingPaste() }
        layoutPanel()
    }
}

/// Janela que nunca pega o teclado: você continua digitando no seu app.
final class StackPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Aceita o primeiro clique mesmo sem a janela estar ativa (para os botões funcionarem).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
