import AppKit
import SwiftData
import SwiftUI

/// Painel sem bordas que pode receber teclado.
/// Por padrão, janelas sem borda não podem virar "key window".
final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Mostra e esconde a barra de histórico e executa as ações sobre os itens.
///
/// O segredo para colar no app certo: o painel é `nonactivatingPanel`. Ele
/// recebe o teclado sem ativar a Prancheta, então o app em que você estava
/// continua na frente. Ao escolher um item, o painel some e mandamos ⌘V.
final class PanelController: NSObject, NSWindowDelegate {
    static let shared = PanelController()

    let state = ShelfState()
    private let preview = PreviewController()
    private var panel: ShelfPanel?
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    private var isHiding = false
    /// Altura da barra: o card mais o espaço das abas, da busca e das margens.
    static let panelHeight: CGFloat = ClipCardView.size.height + 70
    private var panelHeight: CGFloat { Self.panelHeight }
    /// Distância da barra até as bordas da tela.
    private let screenMargin: CGFloat = 8

    private var context: ModelContext { Persistence.container.mainContext }

    func setup() {
        let panel = ShelfPanel(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar // acima do Dock
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.appearance = NSAppearance(named: .darkAqua)
        // Aparece em qualquer Mesa (Space), inclusive sobre apps em tela cheia.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.delegate = self

        let root = ShelfView(state: state, controller: self)
            .modelContainer(Persistence.container)
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = [] // quem define o tamanho é o painel, não o conteúdo
        panel.contentView = hosting
        self.panel = panel
    }

    // MARK: - Mostrar e esconder

    var isShown: Bool { (panel?.isVisible ?? false) && !isHiding }

    /// Acesso à janela para o modo de medição de desempenho.
    var panelForBenchmark: NSPanel? { panel }

    func toggle() {
        isShown ? hide() : show()
    }

    func show() {
        guard let panel, !isShown else { return }
        isHiding = false

        // Abre na tela onde está o mouse, flutuando embaixo com margem nas bordas.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let target = NSRect(x: screen.frame.minX + screenMargin,
                            y: screen.frame.minY + screenMargin,
                            width: screen.frame.width - screenMargin * 2,
                            height: panelHeight)

        state.canPasteDirectly = PasteService.canPasteDirectly
        // Configurações → Privacidade → "Mostrar durante o compartilhamento de tela".
        panel.sharingType = AppSettings.showDuringScreenSharing ? .readOnly : .none
        // O app na frente agora é onde o item vai ser colado.
        let front = NSWorkspace.shared.frontmostApplication
        state.targetAppName = front?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : front?.localizedName
        state.prepareForShow()
        refreshSuggestions(for: front)

        panel.setFrame(target.offsetBy(dx: 0, dy: -panelHeight * 0.3), display: false)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
        installKeyMonitor()
        WelcomeWindowController.shared.noteShortcutUsed()
    }

    func hide(animated: Bool = true) {
        guard let panel, isShown else { return }
        removeKeyMonitor()
        preview.hide()

        guard animated else {
            panel.orderOut(nil)
            return
        }

        isHiding = true
        let target = panel.frame.offsetBy(dx: 0, dy: -panelHeight * 0.3)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                // Se o painel foi reaberto durante a animação, não esconde.
                guard self.isHiding else { return }
                self.isHiding = false
                panel.orderOut(nil)
            }
        })
    }

    /// Clicou fora do painel: fecha.
    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    // MARK: - Teclado

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Devolver nil "consome" a tecla; devolver o evento deixa seguir.
            return self.handleKey(event) ? nil : event
        }
        installScrollMonitor()
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
    }

    // MARK: - Rolagem

    /// A fileira de cards só rola na horizontal. A roda do mouse (e o gesto
    /// vertical do trackpad) manda rolagem vertical, que a fileira ignora; só
    /// com o Shift ela andava. Aqui a rolagem vertical sobre a fileira vira
    /// horizontal, sem precisar do Shift.
    private func installScrollMonitor() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.redirectVerticalScroll(event) else { return event }
            return nil
        }
    }

    /// Devolve `true` se o evento foi tratado (rolou a fileira na horizontal).
    private func redirectVerticalScroll(_ event: NSEvent) -> Bool {
        // Rolagem já horizontal (Shift, ou dois dedos de lado) segue o caminho normal.
        // Com o popover de filtros aberto, a rolagem é dele (a lista de filtros): sem
        // isso a roda atravessava o popover e andava na fileira de cards por trás.
        guard let panel, event.window === panel, state.modal == nil, !state.isFilterOpen,
              abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              let content = panel.contentView,
              let scrollView = Self.horizontalScrollView(in: content, atWindowPoint: event.locationInWindow)
        else { return false }
        // A roda comum manda "linhas"; o trackpad já manda pontos.
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 14
        Self.scroll(scrollView, byVerticalDelta: delta)
        return true
    }

    /// Anda a fileira para o lado: rolar "para baixo" (delta negativo, com a
    /// rolagem natural) mostra os itens mais à direita, como o Shift faz.
    static func scroll(_ scrollView: NSScrollView, byVerticalDelta delta: CGFloat) {
        let clip = scrollView.contentView
        let maxX = max((scrollView.documentView?.frame.width ?? 0) - clip.bounds.width, 0)
        let x = min(max(clip.bounds.origin.x - delta, 0), maxX)
        clip.scroll(to: NSPoint(x: x, y: clip.bounds.origin.y))
        scrollView.reflectScrolledClipView(clip)
    }

    /// Acha, sob o ponto, uma rolagem que só anda na horizontal (a fileira de cards).
    static func horizontalScrollView(in view: NSView, atWindowPoint point: NSPoint) -> NSScrollView? {
        for subview in view.subviews.reversed() {
            if let found = horizontalScrollView(in: subview, atWindowPoint: point) { return found }
        }
        guard let scrollView = view as? NSScrollView, let document = scrollView.documentView else { return nil }
        let local = scrollView.convert(point, from: nil)
        let clip = scrollView.contentView.bounds
        guard scrollView.bounds.contains(local),
              document.frame.width > clip.width + 1,
              document.frame.height <= clip.height + 1 else { return nil }
        return scrollView
    }

    /// Códigos das teclas 1 a 9 da fileira de números.
    private static let digitKeys: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(Shortcut.relevantFlags)
        let command = flags.contains(.command)

        // Com uma janelinha de edição aberta, só o Esc é nosso; o resto é digitação.
        if state.modal != nil {
            if event.keyCode == 53 { state.modal = nil; return true }
            return false
        }

        // Renomeando ali mesmo: Esc cancela, o resto é digitação (Enter confirma no campo).
        if state.renamingItemID != nil || state.renamingPinboardID != nil {
            if event.keyCode == 53 {
                state.renamingItemID = nil
                state.renamingPinboardID = nil
                return true
            }
            return false
        }

        // Popover de filtros aberto: Esc fecha.
        if state.isFilterOpen, event.keyCode == 53 {
            state.isFilterOpen = false
            return true
        }

        let plainModifier = AppSettings.plainTextModifier.flag
        let quickModifier = AppSettings.quickPasteModifier.flag

        // Pinboard anterior / próximo (padrão ⌘← e ⌘→).
        if let next = AppSettings.shortcut(for: .nextBoard), next.matches(event) {
            switchBoard(by: 1)
            return true
        }
        if let previous = AppSettings.shortcut(for: .previousBoard), previous.matches(event) {
            switchBoard(by: -1)
            return true
        }

        // Colagem rápida (padrão ⌘1 a ⌘9).
        if let number = Self.digitKeys[event.keyCode], flags.contains(quickModifier),
           number <= state.visibleIDs.count,
           let item = item(for: state.visibleIDs[number - 1]) {
            paste(item, plainText: quickModifier != plainModifier && flags.contains(plainModifier))
            return true
        }

        // Lista de sugestões da busca aberta: ↑ ↓ escolhem, ↩/Tab usam, Esc fecha.
        if state.suggestions != nil, flags.isEmpty {
            switch event.keyCode {
            case 125: state.moveSuggestion(by: 1); return true   // ↓
            case 126: state.moveSuggestion(by: -1); return true  // ↑
            case 36, 76, 48: state.acceptSuggestion(); return true
            case 53: state.dismissSuggestions(); return true
            default: break
            }
        }

        switch event.keyCode {
        case 53: // Esc: fecha a pré-visualização, depois limpa a busca, depois a barra
            if preview.isShown {
                preview.hide(cardFrame: selectedCardScreenFrame)
            } else if state.isMultiSelecting {
                state.clearMultiSelection()
            } else if !state.search.isEmpty {
                state.search = ""
            } else {
                hide()
            }
            return true
        case 123 where !command: // ←  (⇧← estica a seleção)
            if flags.contains(.shift) { state.extendSelection(by: -1) } else { state.moveSelection(by: -1) }
            return true
        case 124 where !command: // →  (⇧→ estica a seleção)
            if flags.contains(.shift) { state.extendSelection(by: 1) } else { state.moveSelection(by: 1) }
            return true
        case 36, 76: // Return / Enter (com o modificador de texto simples: sem formatação)
            if state.isMultiSelecting {
                pasteSelection(plainText: flags.contains(plainModifier))
            } else if let item = currentItem {
                paste(item, plainText: flags.contains(plainModifier))
            }
            return true
        case 49 where state.search.isEmpty && flags.isEmpty: // Espaço
            togglePreview()
            return true
        case 51 where command || state.search.isEmpty: // ⌫ (com a busca vazia) ou ⌘⌫
            if state.isMultiSelecting {
                state.modal = .confirmDeleteSelection
            } else if let item = currentItem {
                delete(item)
            }
            return true
        default:
            break
        }

        guard command, let characters = event.charactersIgnoringModifiers else { return false }

        switch characters.lowercased() {
        case "c" where state.search.isEmpty:
            if state.isMultiSelecting {
                copySelection()
            } else if let item = currentItem {
                copy(item)
            }
            return true
        case "a" where state.search.isEmpty:
            state.selectAll()
            return true
        case "e":
            if let item = currentItem, item.kind == .text || item.kind == .link {
                state.modal = .edit(item.persistentModelID)
            }
            return true
        case "r":
            if let item = currentItem { state.renamingItemID = item.persistentModelID }
            return true
        case "n":
            state.modal = .newText
            return true
        case "f":
            state.focusSearchRequest += 1
            return true
        case ",":
            SettingsWindowController.shared.show()
            return true
        case "w":
            hide()
            return true
        case "q":
            NSApp.terminate(nil)
            return true
        default:
            return false
        }
    }

    /// Lê a janela do app da frente e atualiza a aba Sugestões (se ligada e liberada).
    private func refreshSuggestions(for app: NSRunningApplication?) {
        state.suggestedIDs = []
        guard AppSettings.smartSuggestions, SmartSuggester.hasAccess, let app,
              app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        state.isSuggesting = true
        let pid = app.processIdentifier
        let bundleID = app.bundleIdentifier
        Task { @MainActor in
            let ids = await SmartSuggester.shared.suggest(forProcess: pid, bundleID: bundleID)
            state.suggestedIDs = ids
            state.isSuggesting = false
        }
    }

    /// Botão "Permitir Acesso à Tela…" / "Ativar Sugestões".
    func enableSuggestions() {
        UserDefaults.standard.set(true, forKey: SettingsKey.smartSuggestions)
        if !SmartSuggester.hasAccess { SmartSuggester.requestAccess() }
        state.toast = SmartSuggester.hasAccess ? "Sugestões ativadas" : "Libere a Prancheta em Gravação de Tela e reabra o app"
        refreshSuggestions(for: NSWorkspace.shared.frontmostApplication)
    }

    func disableSuggestions() {
        UserDefaults.standard.set(false, forKey: SettingsKey.smartSuggestions)
        state.suggestedIDs = []
        state.board = .history
    }

    /// Passa para a aba seguinte (ou anterior): histórico, favoritos, pinboards.
    private func switchBoard(by offset: Int) {
        let pinboards = (try? context.fetch(FetchDescriptor<Pinboard>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let boards: [ShelfState.Board] = [.smart, .history, .favorites] + pinboards.map { .pinboard($0.persistentModelID) }
        let index = boards.firstIndex(of: state.board) ?? 0
        state.board = boards[(index + offset + boards.count) % boards.count]
        state.selectedID = nil
        state.clearMultiSelection()
    }

    // MARK: - Ações sobre os itens

    var currentItem: ClipItem? { state.currentID.flatMap(item(for:)) }

    /// Os itens que a ação vale: a seleção múltipla, ou só o card atual.
    var selectedItems: [ClipItem] { state.targetIDs.compactMap(item(for:)) }

    func item(for id: PersistentIdentifier) -> ClipItem? {
        context.model(for: id) as? ClipItem
    }

    func pinboard(for id: PersistentIdentifier) -> Pinboard? {
        context.model(for: id) as? Pinboard
    }

    /// Cola (ou só copia, conforme a configuração) o link sem rastreadores.
    func pasteCleanLink(_ item: ClipItem) {
        guard let cleaned = LinkCleaner.clean(item.text) else { return paste(item) }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(cleaned, forType: .string)
        ClipboardMonitor.shared.markOwnChange()
        item.createdAt = .now
        save()
        SoundEffects.play()

        guard AppSettings.pasteDestination == .activeApp else { return hide() }
        hide(animated: false)
        guard PasteService.canPasteDirectly else { return PasteService.requestPermission(automatic: true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { PasteService.sendPasteShortcut() }
    }

    /// Copia o item e cola no app que estava na frente.
    func paste(_ item: ClipItem, plainText: Bool = false) {
        let plain = plainText || AppSettings.alwaysPlainText

        // Configurações → Colar Itens → "Para a Área de Transferência": só copia.
        guard AppSettings.pasteDestination == .activeApp else {
            copy(item, plainText: plain)
            return
        }

        PasteService.copy(item, plainText: plain)
        save()
        SoundEffects.play()
        hide(animated: false)

        guard PasteService.canPasteDirectly else {
            // Sem permissão, o item fica copiado e o sistema pede a permissão.
            PasteService.requestPermission(automatic: true)
            return
        }
        // Espera o foco voltar para o outro app antes de mandar o ⌘V.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            PasteService.sendPasteShortcut()
        }
    }

    /// Cola todos os itens selecionados, na ordem da seleção.
    func pasteSelection(plainText: Bool = false) {
        let items = selectedItems
        guard items.count > 1 else {
            if let item = items.first { paste(item, plainText: plainText) }
            return
        }
        guard AppSettings.pasteDestination == .activeApp else { return copySelection() }

        PasteService.copy(items)
        SoundEffects.play()
        hide(animated: false)

        guard PasteService.canPasteDirectly else {
            PasteService.requestPermission(automatic: true)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            PasteService.sendPasteShortcut()
        }
    }

    /// Copia todos os itens selecionados, sem colar.
    func copySelection() {
        let items = selectedItems
        guard items.count > 1 else {
            if let item = items.first { copy(item) }
            return
        }
        PasteService.copy(items)
        SoundEffects.play()
        hide()
    }

    /// Apaga todos os itens selecionados; a seleção passa para o card ao lado.
    func deleteSelection() {
        let items = selectedItems
        guard items.count > 1 else {
            if let item = items.first { delete(item) }
            return
        }
        let doomed = Set(items.map(\.persistentModelID))
        let visible = state.visibleIDs
        let lastIndex = visible.lastIndex(where: doomed.contains) ?? 0
        let next = visible[(lastIndex + 1)...].first { !doomed.contains($0) }
            ?? visible.last { !doomed.contains($0) }
        state.clearMultiSelection()
        state.selectedID = next
        state.selectionAnchor = next
        items.forEach(context.delete)
        save()
        showToast("\(items.count) itens excluídos")
    }

    func markFavorite(_ items: [ClipItem]) {
        for item in items where !item.isFavorite {
            item.isFavorite = true
            item.expiresAt = nil
        }
        save()
        showToast("\(items.count) itens nos Favoritos")
    }

    func pin(_ items: [ClipItem], to pinboard: Pinboard) {
        for item in items where !item.pinboards.contains(pinboard) {
            item.pinboards.append(pinboard)
            item.expiresAt = nil
        }
        save()
        showToast("\(items.count) itens fixados em “\(pinboard.name)”")
    }

    func addToStack(_ items: [ClipItem]) {
        items.forEach { StackController.shared.add($0) }
    }

    /// Só copia, sem colar.
    func copy(_ item: ClipItem, plainText: Bool = false) {
        PasteService.copy(item, plainText: plainText || AppSettings.alwaysPlainText)
        save()
        SoundEffects.play()
        hide()
    }

    /// Copia um texto avulso (ex.: o texto reconhecido numa imagem). Ele entra
    /// no histórico como um item novo.
    func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        SoundEffects.play()
        hide()
    }

    /// Salva o texto editado. A formatação guardada era do texto antigo, então sai.
    func updateText(of item: ClipItem, to text: String) {
        item.text = text
        item.rtfData = nil
        item.htmlData = nil
        if item.kind == .text || item.kind == .link {
            item.kindRaw = (ClipboardMonitor.isLink(text) ? ClipKind.link : .text).rawValue
            item.linkPreviewLoaded = false
            item.linkTitle = nil
            item.linkImageData = nil
        }
        item.recomputeByteSize()
        item.refreshSearchIndex()
        item.sensitiveKindRaw = AppSettings.sensitiveDetection
            ? SensitiveDetector.detect(text, categories: AppSettings.sensitiveCategories)?.rawValue : nil
        save()
        if item.sensitiveKind == nil { LinkPreviewService.shared.fetchIfNeeded(item) }
    }

    /// "Novo Item de Texto" (⌘N): cria um item digitado à mão.
    @discardableResult
    func createTextItem(_ text: String) -> ClipItem? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let item = ClipItem(kind: ClipboardMonitor.isLink(text) ? .link : .text, text: text,
                            sourceAppBundleID: Bundle.main.bundleIdentifier, sourceAppName: "Prancheta")
        if AppSettings.sensitiveDetection {
            item.sensitiveKindRaw = SensitiveDetector.detect(text, categories: AppSettings.sensitiveCategories)?.rawValue
        }
        item.refreshSearchIndex()
        context.insert(item)
        save()
        state.board = .history
        state.selectedID = item.persistentModelID
        LinkPreviewService.shared.fetchIfNeeded(item)
        return item
    }

    func delete(_ item: ClipItem) {
        // A seleção passa para o card ao lado, e não volta para o primeiro.
        let id = item.persistentModelID
        if id == state.currentID, let index = state.visibleIDs.firstIndex(of: id) {
            let neighbors = state.visibleIDs
            state.selectedID = index + 1 < neighbors.count ? neighbors[index + 1]
                : (index > 0 ? neighbors[index - 1] : nil)
        }
        context.delete(item)
        save()
    }

    // MARK: - Pré-visualização

    func togglePreview() {
        if preview.isShown {
            preview.hide(cardFrame: selectedCardScreenFrame)
        } else {
            showPreview()
        }
    }

    /// Chamado quando a seleção muda: a pré-visualização acompanha o card.
    func refreshPreview() {
        guard preview.isShown else { return }
        showPreview()
    }

    /// O card selecionado em coordenadas de tela (a janela conta de cima para baixo).
    private var selectedCardScreenFrame: NSRect? {
        let card = state.selectedCardFrame
        guard let panel, card != .zero else { return nil }
        return NSRect(x: panel.frame.minX + card.minX, y: panel.frame.maxY - card.maxY,
                      width: card.width, height: card.height)
    }

    private func showPreview() {
        guard let panel, let screen = panel.screen, let item = currentItem else {
            preview.hide()
            return
        }
        preview.show(item, above: panel.frame, on: screen, from: selectedCardScreenFrame)
    }

    func toggleFavorite(_ item: ClipItem) {
        item.isFavorite.toggle()
        if item.isFavorite { item.expiresAt = nil } // favorito não se apaga sozinho
        save()
    }

    func toggle(_ item: ClipItem, in pinboard: Pinboard) {
        if let index = item.pinboards.firstIndex(of: pinboard) {
            item.pinboards.remove(at: index)
        } else {
            item.pinboards.append(pinboard)
            item.expiresAt = nil // item fixado não se apaga sozinho
        }
        save()
    }

    /// Fixa no pinboard (sem tirar, se já estiver). Usado ao soltar um card na aba.
    func pin(_ item: ClipItem, to pinboard: Pinboard) {
        if !item.pinboards.contains(pinboard) {
            item.pinboards.append(pinboard)
            item.expiresAt = nil
            save()
        }
        showToast("Fixado em “\(pinboard.name)”")
    }

    func markFavorite(_ item: ClipItem) {
        if !item.isFavorite { toggleFavorite(item) }
        showToast("Adicionado aos Favoritos")
    }

    func showToast(_ message: String) {
        state.toast = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            if self?.state.toast == message { self?.state.toast = nil }
        }
    }

    @discardableResult
    func createPinboard(name: String, colorHex: String) -> Pinboard {
        let pinboard = Pinboard(name: name, colorHex: colorHex)
        context.insert(pinboard)
        save()
        return pinboard
    }

    /// Cria o pinboard já em edição na barra de abas ("Sem Título"), como no Paste.
    func beginNewPinboard(adding item: ClipItem? = nil) {
        let count = (try? context.fetchCount(FetchDescriptor<Pinboard>())) ?? 0
        let pinboard = createPinboard(name: "Sem Título",
                                      colorHex: PinboardPalette.colors[count % PinboardPalette.colors.count])
        if let item { toggle(item, in: pinboard) }
        state.board = .pinboard(pinboard.persistentModelID)
        state.renamingPinboardID = pinboard.persistentModelID
    }

    /// Confirma o nome digitado na aba (vazio mantém o nome atual).
    func finishRename(_ pinboard: Pinboard, to text: String) {
        guard state.renamingPinboardID == pinboard.persistentModelID else { return }
        state.renamingPinboardID = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { pinboard.name = trimmed }
        save()
    }

    /// Confirma o nome digitado no card (vazio volta para o nome do tipo).
    func finishRename(_ item: ClipItem, to text: String) {
        guard state.renamingItemID == item.persistentModelID else { return }
        state.renamingItemID = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        item.title = trimmed.isEmpty ? nil : trimmed
        item.refreshSearchIndex()
        save()
    }

    func deletePinboard(_ pinboard: Pinboard) {
        if state.board == .pinboard(pinboard.persistentModelID) {
            state.board = .history
        }
        context.delete(pinboard) // os itens continuam no histórico
        save()
    }

    /// Apaga o histórico, mas mantém favoritos e itens em pinboards.
    func clearHistory() {
        ClipboardMonitor.shared.clearHistory()
    }

    func revealInFinder(_ item: ClipItem) {
        NSWorkspace.shared.activateFileViewerSelecting(item.fileURLs)
        hide()
    }

    func openLink(_ item: ClipItem) {
        guard let url = item.linkURL, LinkSafety.isWebURL(url) else { return }
        NSWorkspace.shared.open(url)
        hide()
    }

    /// Conteúdo entregue quando um card é arrastado para outro app.
    func dragProvider(for item: ClipItem) -> NSItemProvider {
        // Arrastar um card da seleção leva a seleção toda (quando são só textos e links).
        if state.isMultiSelecting, state.multiSelection.contains(item.persistentModelID),
           let combined = ClipDrag.combinedTextProvider(for: selectedItems) {
            return combined
        }
        return ClipDrag.provider(for: item)
    }

    func save() {
        try? context.save()
    }
}
