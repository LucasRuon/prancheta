import SwiftData
import SwiftUI

/// A barra inteira: abas e busca em cima, cards embaixo.
struct ShelfView: View {
    @Bindable var state: ShelfState
    let controller: PanelController

    /// Quantos itens recentes o @Query mantém. Carregar a tabela inteira (16 mil
    /// itens: 280 ms e ~400 MB) a cada mudança travava o app; a janela custa
    /// uns 20 ms e não cresce com o histórico.
    private static let windowSize = 1500

    // @Query busca no banco e redesenha a tela sozinho quando algo muda.
    @Query private var recent: [ClipItem]
    @Query(sort: \Pinboard.createdAt) private var pinboards: [Pinboard]

    /// Histórico inteiro e favoritos, carregados só quando preciso (busca,
    /// rolagem além da janela, aba Favoritos) e descartados a cada gravação.
    @State private var fullCache = ItemCache(descriptor: {
        FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
    })
    @State private var favoritesCache = ItemCache(descriptor: {
        FetchDescriptor<ClipItem>(predicate: #Predicate { $0.isFavorite },
                                  sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
    })
    /// Muda a cada gravação, para a lista redesenhar com os caches novos.
    @State private var saveCount = 0

    @FocusState private var searchFocused: Bool
    @AppStorage(SettingsKey.smartSuggestions) private var smartEnabled = false

    // Configurações que mudam o que aparece nos menus e nos cards.
    @AppStorage(SettingsKey.pasteDestination) private var pasteDestination = PasteDestination.activeApp.rawValue
    @AppStorage(SettingsKey.plainTextModifier) private var plainTextModifier = ModifierChoice.shift.rawValue
    @AppStorage(SettingsKey.quickPasteModifier) private var quickPasteModifier = ModifierChoice.command.rawValue

    init(state: ShelfState, controller: PanelController) {
        _state = Bindable(state)
        self.controller = controller
        var window = FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        window.fetchLimit = Self.windowSize
        _recent = Query(window)
    }

    /// A janela está cheia: pode haver mais itens além dela.
    private var windowIsTruncated: Bool { recent.count >= Self.windowSize }

    /// Só carrega o histórico inteiro com busca ou ao rolar até o fim da janela.
    private var needsFullSet: Bool {
        windowIsTruncated && (!state.search.isEmpty || state.displayLimit >= Self.windowSize - 10)
    }

    private var allItems: [ClipItem] {
        if needsFullSet { return fullCache.items() }
        fullCache.release() // volta ao uso normal: libera a memória
        return recent
    }

    private var plainModifier: ModifierChoice { ModifierChoice(rawValue: plainTextModifier) ?? .shift }
    private var quickModifier: ModifierChoice { ModifierChoice(rawValue: quickPasteModifier) ?? .command }

    var body: some View {
        let _ = saveCount // gravação nova: refaz a lista com os caches novos
        let matches = filteredItems
        let items = Array(matches.prefix(state.displayLimit))
        let hasMore = matches.count > items.count

        VStack(spacing: 12) {
            topBar
                .zIndex(1) // sugestões da busca por cima dos cards
            cardStrip(items, hasMore: hasMore)
        }
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1))
        }
        .overlay(alignment: .bottom) { toastView }
        .overlay(alignment: .bottom) { selectionBar }
        .overlay { modalLayer }
        .overlayPreferenceValue(FilterButtonAnchor.self) { filterLayer($0) }
        .animation(.easeOut(duration: 0.16), value: state.isFilterOpen)
        .onChange(of: items.map(\.persistentModelID), initial: true) { _, ids in
            state.visibleIDs = ids
        }
        .onChange(of: recent.count, initial: true) {
            // Apps que aparecem no histórico recente, do mais usado ao menos usado.
            let counts = Dictionary(recent.compactMap(\.sourceAppName).map { ($0, 1) }, uniquingKeysWith: +)
            state.knownApps = counts.sorted { $0.value > $1.value }.map(\.key)
            var bundles: [String: String] = [:]
            for item in allItems {
                if let name = item.sourceAppName, let id = item.sourceAppBundleID, bundles[name] == nil { bundles[name] = id }
            }
            state.knownAppBundles = bundles
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            fullCache.release()
            favoritesCache.release()
            saveCount += 1
        }
        .onChange(of: state.search) {
            state.suggestionIndex = 0 // lista nova começa do primeiro
        }
        .onChange(of: state.focusSearchRequest) {
            searchFocused = true
        }
        .onChange(of: state.modal == nil) { _, isClosed in
            if isClosed { searchFocused = true }
        }
    }

    /// Card solto numa aba: aplica a ação ao card que estava sendo arrastado.
    private func dropDraggedItem(_ action: (ClipItem) -> Void) -> Bool {
        defer { state.draggingItemID = nil }
        guard let id = state.draggingItemID, let item = controller.item(for: id) else { return false }
        // Arrastar um card da seleção múltipla leva todos os selecionados.
        if state.isMultiSelecting, state.multiSelection.contains(id) {
            controller.selectedItems.forEach(action)
        } else {
            action(item)
        }
        return true
    }

    /// Faixa de baixo quando há vários cards selecionados: quantos são e o que dá para fazer.
    @ViewBuilder
    private var selectionBar: some View {
        if state.isMultiSelecting, state.toast == nil {
            HStack(spacing: 10) {
                Text("\(state.multiSelection.count) selecionados")
                    .font(.system(size: 12, weight: .semibold))
                Text("↩ cola   ⌘C copia   ⌫ exclui   esc cancela")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(.thickMaterial, in: Capsule())
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast = state.toast {
            Label(toast, systemImage: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.thickMaterial, in: Capsule())
                .padding(.bottom, 10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Filtro

    private var filteredItems: [ClipItem] {
        let base: [ClipItem]
        switch state.board {
        case .smart:
            let byID = Dictionary(allItems.map { ($0.persistentModelID, $0) }, uniquingKeysWith: { first, _ in first })
            base = state.suggestedIDs.compactMap { byID[$0] }
        case .history:
            base = allItems
        case .favorites:
            base = windowIsTruncated ? favoritesCache.items() : recent.filter(\.isFavorite)
        case .pinboard(let id):
            base = (pinboards.first { $0.persistentModelID == id }?.items ?? [])
                .sorted { $0.createdAt > $1.createdAt }
        }

        // Busca com filtros: app:, tipo:, data: e palavras ou "frases".
        let query = SearchQuery.parse(state.search)
        guard !query.isEmpty else { return base }
        return base.filter { query.matches($0) }
    }

    // MARK: - Barra de cima

    private var topBar: some View {
        HStack(spacing: 8) {
            Spacer()

            searchField
            filterButton
            filterChips

            BoardTab(title: "Sugestões", showsOrb: true,
                     isSelected: state.board == .smart) { state.board = .smart }
            BoardTab(title: "Área de transferência", systemImage: "clock",
                     isSelected: state.board == .history) { state.board = .history }
            BoardTab(title: "Favoritos", systemImage: "star.fill",
                     isSelected: state.board == .favorites,
                     onDropItem: { dropDraggedItem { controller.markFavorite($0) } }) { state.board = .favorites }

            ForEach(pinboards) { pinboard in
                let id = pinboard.persistentModelID
                BoardTab(title: pinboard.name, dotColor: Color(hex: pinboard.colorHex),
                         isSelected: state.board == .pinboard(id),
                         isEditing: state.renamingPinboardID == id,
                         onRename: { controller.finishRename(pinboard, to: $0) },
                         onDropItem: { dropDraggedItem { controller.pin($0, to: pinboard) } }) { state.board = .pinboard(id) }
                    .contextMenu {
                        Button("Renomear") { state.renamingPinboardID = id }
                        Menu("Cor") {
                            ForEach(Array(PinboardPalette.colors.enumerated()), id: \.offset) { index, hex in
                                Toggle(isOn: Binding(
                                    get: { pinboard.colorHex == hex },
                                    set: { _ in pinboard.colorHex = hex; controller.save() }
                                )) {
                                    Label { Text(PinboardPalette.names[index]) } icon: { Image(nsImage: ColorDot.image(hex: hex)) }
                                }
                            }
                        }
                        Divider()
                        Button("Excluir pinboard", role: .destructive) { controller.deletePinboard(pinboard) }
                    }
            }

            Button { controller.beginNewPinboard() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Novo pinboard")

            Spacer()

            if !state.canPasteDirectly {
                Button { PasteService.requestPermission() } label: {
                    Label("Permitir colar direto", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.orange)
                .help("Sem a permissão de Acessibilidade, o item é só copiado (você cola com ⌘V).")
            }

            // Botão comum + NSMenu: o `Menu` do SwiftUI só respondia ao clique em
            // cima das três bolinhas (uns 14 pt) e é instável neste painel.
            Button { showMainMenu() } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Menu da Prancheta")
        }
        .padding(.horizontal, 20)
    }

    /// Menu do botão ⋯: aberto como NSMenu na posição do mouse.
    private func showMainMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(NSMenuItem.action("Sobre a Prancheta") {
            controller.hide(animated: false)
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(nil)
        })
        menu.addItem(NSMenuItem.action("Boas-vindas e Dicas") { WelcomeWindowController.shared.show() })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem.action("Novo Item de Texto", key: "n") { state.modal = .newText })
        menu.addItem(NSMenuItem.action("Configurações…", key: ",") { SettingsWindowController.shared.show() })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem.action(StackController.shared.isActive ? "Fechar Pilha" : "Abrir Pilha") {
            controller.hide(animated: false)
            StackController.shared.toggle()
        })
        menu.addItem(PauseMenu.makeMenuItem())
        menu.addItem(NSMenuItem.action("Limpar Histórico…") { state.modal = .confirmClear })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem.action("Sair da Prancheta", key: "q") { NSApp.terminate(nil) })

        // Fora de uma view (`in: nil`), o ponto é em coordenadas da tela.
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Buscar  (app:  tipo:  data:)", text: $state.search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .frame(width: 200)
                .help("Filtros: app:slack · tipo:imagem, link, texto, arquivo, sensível · data:hoje, ontem, semana, mês ou 12/12 · \"frase exata\". ↑ ↓ escolhem a sugestão, ↩ ou Tab usam.")
            if !state.search.isEmpty {
                Button { state.search = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: Capsule())
        .overlay(alignment: .topLeading) { suggestionList }
        .padding(.trailing, 6)
    }

    /// Botão que abre o popover de filtros.
    private var filterButton: some View {
        let active = !SearchQuery.parse(state.search).filters.isEmpty
        return Button { state.isFilterOpen.toggle() } label: {
            Image(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .font(.system(size: 15))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Color.accentColor : .secondary)
        .help("Filtrar por tipo, app, quadro e data")
        .anchorPreference(key: FilterButtonAnchor.self, value: .bounds) { $0 }
    }

    /// O popover de filtros, preso embaixo do botão, com um fundo que fecha ao clicar fora.
    @ViewBuilder
    private func filterLayer(_ anchor: Anchor<CGRect>?) -> some View {
        if state.isFilterOpen, let anchor {
            GeometryReader { geo in
                let rect = geo[anchor]
                let width: CGFloat = 392
                let height: CGFloat = min(geo.size.height - rect.maxY - 8, 300)
                let x = min(max(rect.midX, width / 2 + 12), geo.size.width - width / 2 - 12)
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture { state.isFilterOpen = false }
                    FilterPopover(state: state, pinboards: pinboards)
                        .frame(width: width, height: height)
                        .position(x: x, y: rect.maxY + 8 + height / 2)
                        .transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity))
                }
            }
        }
    }

    /// Etiquetas dos filtros reconhecidos; clicar tira o filtro.
    @ViewBuilder
    private var filterChips: some View {
        let filters = SearchQuery.parse(state.search).filters
        ForEach(Array(filters.enumerated()), id: \.offset) { _, filter in
            Button { state.remove(filter: filter) } label: {
                HStack(spacing: 4) {
                    Text(filter.label)
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentColor.opacity(0.3), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Tirar este filtro")
        }
    }

    /// Lista de sugestões embaixo da busca (Tab escolhe a primeira).
    @ViewBuilder
    private var suggestionList: some View {
        if let suggestions = state.suggestions {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(suggestions.options.enumerated()), id: \.offset) { index, option in
                    let isHighlighted = index == min(state.suggestionIndex, suggestions.options.count - 1)
                    Button { state.apply(suggestion: option) } label: {
                        HStack {
                            Text(option.trimmingCharacters(in: .whitespaces))
                            Spacer()
                            if isHighlighted {
                                Text("↩").font(.system(size: 10)).foregroundStyle(.tertiary)
                            }
                        }
                        .font(.system(size: 12))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .frame(width: 230, alignment: .leading)
                        .background(isHighlighted ? Color.accentColor.opacity(0.35) : .clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
            .background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.1)))
            .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
            .offset(y: 32)
        }
    }

    // MARK: - Cards

    private func cardStrip(_ items: [ClipItem], hasMore: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { index, item in
                        let id = item.persistentModelID
                        ClipCardView(item: item,
                                     isSelected: state.isSelected(id),
                                     selectionNumber: state.selectionNumber(of: id),
                                     shortcutLabel: index < 9 ? "\(quickModifier.symbol)\(index + 1)" : nil,
                                     isRenaming: state.renamingItemID == id,
                                     onRename: { controller.finishRename(item, to: $0) })
                            .id(id)
                            .background {
                                if id == state.currentID {
                                    GeometryReader { geo in
                                        Color.clear
                                            .onAppear { state.selectedCardFrame = geo.frame(in: .global) }
                                            .onChange(of: geo.frame(in: .global)) { _, frame in
                                                state.selectedCardFrame = frame
                                            }
                                    }
                                }
                            }
                            // Um gesto só: dois gestos de clique juntos impedem o arrastar.
                            .onTapGesture {
                                let event = NSApp.currentEvent
                                let flags = event?.modifierFlags.intersection(Shortcut.relevantFlags) ?? []
                                if flags.contains(.command) {
                                    state.toggleInSelection(id)      // ⌘+clique: soma ou tira
                                } else if flags.contains(.shift) {
                                    state.extendSelection(to: id)    // ⇧+clique: seleciona o trecho
                                } else if (event?.clickCount ?? 1) >= 2 {
                                    controller.paste(item)
                                } else {
                                    state.clearMultiSelection()
                                    state.selectedID = id
                                    state.selectionAnchor = id
                                }
                            }
                            .contextMenu {
                                if state.isMultiSelecting, state.multiSelection.contains(id) {
                                    selectionMenu
                                } else {
                                    cardMenu(for: item)
                                }
                            }
                            .onDrag {
                                state.draggingItemID = id
                                return controller.dragProvider(for: item)
                            }
                            .onAppear {
                                // Chegou perto do fim do que está desenhado: carrega mais.
                                if hasMore, index >= items.count - 10 {
                                    state.displayLimit += ShelfState.pageSize
                                }
                            }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
            .onChange(of: state.currentID) { _, id in
                controller.refreshPreview()
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) }
            }
        }
        .overlay {
            if state.board == .smart, !(smartEnabled && SmartSuggester.hasAccess) {
                SmartIntroView(isEnabled: smartEnabled, hasAccess: SmartSuggester.hasAccess,
                               onAllow: { controller.enableSuggestions() },
                               onDisable: { controller.disableSuggestions() })
            } else if items.isEmpty {
                emptyState
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        let message: String = if !state.search.isEmpty {
            "Nada encontrado para “\(state.search)”"
        } else {
            switch state.board {
            case .smart: state.isSuggesting ? "Lendo a janela…" : "Nenhuma sugestão para esta janela"
            case .history: "Copie alguma coisa e ela aparece aqui"
            case .favorites: "Clique com o botão direito num card e escolha Favoritar"
            case .pinboard: "Clique com o botão direito num card e escolha Adicionar ao pinboard"
            }
        }
        Text(message)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
    }

    /// Menu do botão direito num card que faz parte de uma seleção múltipla.
    @ViewBuilder
    private var selectionMenu: some View {
        let count = state.multiSelection.count
        if pasteDestination == PasteDestination.clipboard.rawValue {
            Button("Copiar \(count) Itens para a Área de Transferência") { controller.pasteSelection() }
        } else {
            Button("Colar \(count) Itens em \(state.targetAppName ?? "app da frente")") { controller.pasteSelection() }
        }
        Button("Copiar \(count) Itens") { controller.copySelection() }

        Divider()

        Menu("Fixar") {
            ForEach(pinboards) { pinboard in
                Button(pinboard.name) { controller.pin(controller.selectedItems, to: pinboard) }
            }
        }
        .disabled(pinboards.isEmpty)
        Button("Adicionar à Pilha") { controller.addToStack(controller.selectedItems) }
        Button("Favoritar") { controller.markFavorite(controller.selectedItems) }

        Divider()

        Button("Excluir \(count) Itens", role: .destructive) { state.modal = .confirmDeleteSelection }
        Button("Limpar Seleção") { state.clearMultiSelection() }
    }

    /// Menu do botão direito, na mesma ordem do Paste. Os atalhos mostrados
    /// à direita funcionam com a barra aberta (veja `PanelController.handleKey`).
    @ViewBuilder
    private func cardMenu(for item: ClipItem) -> some View {
        let id = item.persistentModelID
        let isTextual = item.kind == .text || item.kind == .link

        if pasteDestination == PasteDestination.clipboard.rawValue {
            Button("Copiar para a Área de Transferência") { controller.paste(item) }
                .keyboardShortcut(.return, modifiers: [])
        } else {
            Button("Colar em \(state.targetAppName ?? "app da frente")") { controller.paste(item) }
                .keyboardShortcut(.return, modifiers: [])
        }
        if isTextual {
            Button("Colar como Texto Sem Formatação") { controller.paste(item, plainText: true) }
                .keyboardShortcut(.return, modifiers: plainModifier.eventModifiers)
        }
        if item.kind == .link, LinkCleaner.trackerCount(item.text) > 0 {
            Button(pasteDestination == PasteDestination.clipboard.rawValue ? "Copiar Link Limpo" : "Colar Link Limpo") {
                controller.pasteCleanLink(item)
            }
        }
        Button("Copiar") { controller.copy(item) }
            .keyboardShortcut("c")

        Divider()

        if isTextual {
            Button("Editar") { state.modal = .edit(id) }
                .keyboardShortcut("e")
        }
        Button("Renomear") { state.renamingItemID = id }
            .keyboardShortcut("r")
        Button("Excluir", role: .destructive) { controller.delete(item) }
            .keyboardShortcut(.delete, modifiers: [])

        Divider()

        Menu("Fixar") {
            ForEach(pinboards) { pinboard in
                Toggle(pinboard.name, isOn: Binding(
                    get: { item.pinboards.contains(pinboard) },
                    set: { _ in controller.toggle(item, in: pinboard) }
                ))
            }
            if !pinboards.isEmpty { Divider() }
            Button("Novo pinboard…") { controller.beginNewPinboard(adding: item) }
        }
        Button("Adicionar à Pilha") { StackController.shared.add(item) }
        Button(item.isFavorite ? "Remover dos Favoritos" : "Favoritar") {
            controller.toggleFavorite(item)
        }
        if case .pinboard(let boardID) = state.board, let pinboard = controller.pinboard(for: boardID) {
            Button("Remover de “\(pinboard.name)”") { controller.toggle(item, in: pinboard) }
        }

        Divider()

        Button("Pré-visualização") {
            state.selectedID = id
            controller.togglePreview()
        }
        .keyboardShortcut(.space, modifiers: [])
        shareMenu(for: item)
        if let ocrText = item.ocrText {
            Button("Copiar Texto da Imagem") { controller.copyText(ocrText) }
        }
        if item.kind == .link {
            Button("Abrir no Navegador") { controller.openLink(item) }
        }
        if item.kind == .file {
            Button("Mostrar no Finder") { controller.revealInFinder(item) }
        }
    }

    /// "Compartilhar" com o submenu do sistema (AirDrop, Mensagens, Mail...).
    @ViewBuilder
    private func shareMenu(for item: ClipItem) -> some View {
        switch item.kind {
        case .text:
            ShareLink("Compartilhar", item: item.text)
        case .link:
            if let url = item.linkURL { ShareLink("Compartilhar", item: url) }
        case .image:
            if let url = Thumbnails.temporaryFile(for: item) { ShareLink("Compartilhar", item: url) }
        case .file:
            ShareLink("Compartilhar", items: item.fileURLs)
        }
    }

    // MARK: - Janelinhas de edição

    /// As edições abrem dentro do próprio painel, e não em janelas separadas:
    /// uma janela nova tiraria o foco do painel, e o painel fecharia.
    @ViewBuilder
    private var modalLayer: some View {
        if let modal = state.modal {
            ZStack {
                Color.black.opacity(0.45)
                    .onTapGesture { closeModal() }

                switch modal {
                case .edit(let id):
                    if let item = controller.item(for: id) {
                        EditTextView(title: "Editar texto", initialText: item.text,
                                     onSave: { text in
                                         controller.updateText(of: item, to: text)
                                         closeModal()
                                     },
                                     onCancel: closeModal)
                    }
                case .newText:
                    EditTextView(title: "Novo item de texto", initialText: "",
                                 onSave: { text in
                                     controller.createTextItem(text)
                                     closeModal()
                                 },
                                 onCancel: closeModal)
                case .confirmDeleteSelection:
                    ConfirmDeleteSelectionView(count: state.multiSelection.count, onConfirm: {
                        controller.deleteSelection()
                        state.modal = nil
                    }, onCancel: closeModal)
                case .confirmClear:
                    ConfirmClearView(onConfirm: {
                        controller.clearHistory()
                        closeModal()
                    }, onCancel: closeModal)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func closeModal() {
        state.modal = nil
        controller.save()
    }
}

/// Aba da barra de cima (histórico, favoritos ou pinboard).
struct BoardTab: View {
    let title: String
    var systemImage: String?
    var dotColor: Color?
    /// Mostra a esfera animada no lugar do ícone (aba Sugestões).
    var showsOrb = false
    let isSelected: Bool
    /// O nome está sendo digitado na própria aba.
    var isEditing = false
    var onRename: (String) -> Void = { _ in }
    /// Se definido, a aba aceita cards soltos nela.
    var onDropItem: (() -> Bool)?
    let action: () -> Void

    @State private var isTargeted = false
    @State private var isHovering = false

    var body: some View {
        if isEditing {
            editingTab
        } else {
            tab
        }
    }

    /// Aba em edição: círculo da cor, campo com o nome selecionado e anel de destaque.
    private var editingTab: some View {
        HStack(spacing: 6) {
            if let dotColor { Circle().fill(dotColor).frame(width: 9, height: 9) }
            InlineNameField(initialText: title, placeholder: "Nome do pinboard",
                            font: .system(size: 12, weight: .medium), onFinish: onRename)
                .frame(minWidth: 70, maxWidth: 160)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.16), in: Capsule())
        .overlay { Capsule().strokeBorder(Color.accentColor, lineWidth: 2) }
    }

    private var tab: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
                if showsOrb { SmartOrb(size: 15) }
                if let dotColor {
                    Circle().fill(dotColor).frame(width: 9, height: 9)
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(background, in: Capsule())
            .overlay {
                if isTargeted { Capsule().strokeBorder(Color.accentColor, lineWidth: 2) }
            }
            .contentShape(Capsule())
            .scaleEffect(isTargeted ? 1.08 : 1)
            .animation(.easeOut(duration: 0.12), value: isTargeted)
            .animation(.easeOut(duration: 0.1), value: isHovering)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected || isTargeted || isHovering ? .primary : .secondary)
        .onHover { isHovering = $0 }
        .onDrop(of: [.data, .text, .image, .fileURL, .url], isTargeted: onDropItem == nil ? nil : $isTargeted) { _ in
            onDropItem?() ?? false
        }
    }

    private var background: Color {
        if isTargeted { return Color.accentColor.opacity(0.35) }
        if isSelected { return Color.white.opacity(0.16) }
        // Pré-seleção ao passar o mouse: um destaque mais leve que o da aba ativa.
        return isHovering ? Color.white.opacity(0.09) : .clear
    }
}

/// Submenu "Pausar a Prancheta", usado na barra de menus e no menu ⋯ da barra.
struct PauseMenu: View {
    var body: some View {
        let monitor = ClipboardMonitor.shared
        Menu(Self.title(for: monitor)) {
            if monitor.isPaused {
                Button("Retomar Agora") { monitor.resume() }
                Divider()
            }
            Button("Por 5 minutos") { monitor.pause(for: 5 * 60) }
            Button("Por 15 minutos") { monitor.pause(for: 15 * 60) }
            Button("Por 1 hora") { monitor.pause(for: 60 * 60) }
            Button("Até eu retomar") { monitor.pause(for: nil) }
        }
    }

    static func title(for monitor: ClipboardMonitor) -> String {
        guard let until = monitor.pausedUntil else { return "Pausar a Prancheta" }
        if until == .distantFuture { return "Pausado" }
        return "Pausado até \(until.formatted(date: .omitted, time: .shortened))"
    }

    /// O mesmo submenu, em AppKit, para o menu do botão ⋯.
    static func makeMenuItem() -> NSMenuItem {
        let monitor = ClipboardMonitor.shared
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        if monitor.isPaused {
            submenu.addItem(NSMenuItem.action("Retomar Agora") { monitor.resume() })
            submenu.addItem(.separator())
        }
        submenu.addItem(NSMenuItem.action("Por 5 minutos") { monitor.pause(for: 5 * 60) })
        submenu.addItem(NSMenuItem.action("Por 15 minutos") { monitor.pause(for: 15 * 60) })
        submenu.addItem(NSMenuItem.action("Por 1 hora") { monitor.pause(for: 60 * 60) })
        submenu.addItem(NSMenuItem.action("Até eu retomar") { monitor.pause(for: nil) })

        let item = NSMenuItem(title: title(for: monitor), action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }
}

/// Guarda o fechamento de um item de NSMenu (o AppKit só conhece target/action).
private final class MenuAction: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func run() { handler() }
}

extension NSMenuItem {
    /// Item de menu que executa um fechamento. O `target` do AppKit não retém,
    /// então a ação fica guardada em `representedObject`.
    static func action(_ title: String, key: String = "", handler: @escaping () -> Void) -> NSMenuItem {
        let action = MenuAction(handler)
        let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: key)
        item.target = action
        item.representedObject = action
        return item
    }
}

/// Resultado de uma consulta guardado enquanto nada é gravado. Fica fora do
/// @State observável: carregar dentro do `body` não pode disparar redesenho.
final class ItemCache {
    private let makeDescriptor: () -> FetchDescriptor<ClipItem>
    private var loaded: [ClipItem]?

    init(descriptor: @escaping () -> FetchDescriptor<ClipItem>) {
        makeDescriptor = descriptor
    }

    func items() -> [ClipItem] {
        if let loaded { return loaded }
        let result = (try? Persistence.container.mainContext.fetch(makeDescriptor())) ?? []
        loaded = result
        return result
    }

    func release() { loaded = nil }
}

/// Posição do botão de filtros, para o popover se prender nele.
struct FilterButtonAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>?
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Bolinha colorida para menus (imagem que não vira "template" e mantém a cor).
enum ColorDot {
    static func image(hex: String) -> NSImage {
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(Color(hex: hex)).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
