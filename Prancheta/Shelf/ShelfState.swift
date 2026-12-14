import CoreGraphics
import Observation
import SwiftData

/// Estado da barra de histórico: aba aberta, busca, item selecionado e
/// janelinha de edição aberta. Compartilhado entre a interface (SwiftUI) e o
/// controlador do painel (que trata o teclado).
@Observable
final class ShelfState {
    enum Board: Hashable {
        case smart
        case history
        case favorites
        case pinboard(PersistentIdentifier)
    }

    enum Modal: Equatable {
        case edit(PersistentIdentifier)
        case confirmClear
        case newText
        case confirmDeleteSelection
    }

    var board: Board = .history {
        didSet { if board != oldValue { clearMultiSelection() } }
    }
    var search = "" {
        didSet { if search != oldValue { displayLimit = Self.pageSize } }
    }
    /// Quantos cards desenhar. Começa em 300 e cresce ao rolar até o fim: com
    /// milhares de itens, desenhar (e comparar) tudo a cada letra pesaria.
    var displayLimit = ShelfState.pageSize
    static let pageSize = 300
    var selectedID: PersistentIdentifier?
    /// Seleção de vários cards, na ordem em que serão colados (a ordem em que
    /// foram escolhidos). Vazia = só o card selecionado, como sempre foi.
    var multiSelection: [PersistentIdentifier] = []
    /// Ponta fixa do ⇧+clique e do ⇧+setas.
    @ObservationIgnored var selectionAnchor: PersistentIdentifier?
    /// Posição do card selecionado na janela da barra (origem no canto superior
    /// esquerdo). A pré-visualização nasce dali; sem observação para não redesenhar.
    @ObservationIgnored var selectedCardFrame: CGRect = .zero
    /// Card cujo nome está sendo editado ali mesmo, no cabeçalho.
    var renamingItemID: PersistentIdentifier?
    /// Pinboard cujo nome está sendo editado na própria aba.
    var renamingPinboardID: PersistentIdentifier?
    /// Popover com os filtros (tipo, app, quadro, data).
    var isFilterOpen = false
    /// Nome do app → bundle id, para mostrar o ícone nos filtros.
    /// Itens sugeridos para a janela onde se vai colar (aba Sugestões).
    var suggestedIDs: [PersistentIdentifier] = []
    var isSuggesting = false
    var knownAppBundles: [String: String] = [:]
    /// Ids dos cards na tela, na ordem. A interface atualiza; o teclado usa.
    var visibleIDs: [PersistentIdentifier] = [] {
        didSet {
            // Quem saiu da tela (busca mudou, item apagado) sai da seleção.
            guard !multiSelection.isEmpty else { return }
            let visible = Set(visibleIDs)
            let kept = multiSelection.filter(visible.contains)
            if kept.count != multiSelection.count { setMultiSelection(kept) }
        }
    }
    var modal: Modal?
    var canPasteDirectly = false
    /// Nome do app onde o item vai ser colado ("Colar em Ghostty").
    var targetAppName: String?
    /// Mudar esse número pede à interface para focar a busca.
    var focusSearchRequest = 0
    /// Card sendo arrastado (para saber o que foi solto numa aba).
    var draggingItemID: PersistentIdentifier?
    /// Aviso curto no rodapé da barra ("Fixado em Links úteis").
    var toast: String?
    /// Nomes dos apps no histórico (para sugerir no `app:` da busca).
    var knownApps: [String] = []

    /// Sugestão destacada na lista (↑ ↓ mudam).
    var suggestionIndex = 0
    /// Esc fecha a lista; ela volta quando a busca muda.
    var suggestionsDismissedFor: String?

    /// Sugestões para a última palavra da busca (`app:`, `tipo:`, `data:`).
    var suggestions: SearchQuery.Suggestions? {
        guard suggestionsDismissedFor != search else { return nil }
        return SearchQuery.suggestions(for: search, apps: knownApps)
    }

    func moveSuggestion(by offset: Int) {
        guard let count = suggestions?.options.count, count > 0 else { return }
        suggestionIndex = (suggestionIndex + offset + count) % count
    }

    /// Usa a sugestão destacada.
    func acceptSuggestion() {
        guard let options = suggestions?.options, !options.isEmpty else { return }
        apply(suggestion: options[min(suggestionIndex, options.count - 1)])
    }

    func dismissSuggestions() {
        suggestionsDismissedFor = search
    }

    /// Troca a palavra que está sendo digitada pela sugestão escolhida.
    func apply(suggestion option: String) {
        guard let suggestions else { return }
        search = String(search.dropLast(suggestions.replacing.count)) + option
        suggestionIndex = 0
        focusSearchRequest += 1
    }

    /// O filtro `raw` (ex.: `tipo:imagem`) está na busca?
    func hasFilter(_ raw: String) -> Bool {
        let wanted = SearchQuery.fold(raw)
        return SearchQuery.tokenize(search).contains { SearchQuery.fold($0) == wanted }
    }

    /// Liga ou desliga um filtro escrevendo (ou tirando) o trecho na busca.
    func toggleFilter(_ raw: String) {
        let wanted = SearchQuery.fold(raw)
        var tokens = SearchQuery.tokenize(search)
        if let index = tokens.firstIndex(where: { SearchQuery.fold($0) == wanted }) {
            tokens.remove(at: index)
        } else {
            tokens.append(raw)
        }
        search = tokens.isEmpty ? "" : tokens.joined(separator: " ") + " "
    }

    /// Tira um filtro (clicando na etiqueta).
    func remove(filter: SearchQuery.Filter) {
        search = search.replacingOccurrences(of: filter.raw, with: "")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        if !search.isEmpty { search += " " }
        focusSearchRequest += 1
    }

    /// O item selecionado; se nenhum (ou se ele sumiu da tela), o primeiro.
    var currentID: PersistentIdentifier? {
        if let selectedID, visibleIDs.contains(selectedID) { return selectedID }
        return visibleIDs.first
    }

    func moveSelection(by offset: Int) {
        guard !visibleIDs.isEmpty else { return }
        let index = currentID.flatMap { visibleIDs.firstIndex(of: $0) } ?? 0
        let next = min(max(index + offset, 0), visibleIDs.count - 1)
        selectedID = visibleIDs[next]
        selectionAnchor = selectedID
        clearMultiSelection()
    }

    /// ⇧+setas: estica a seleção para o card ao lado.
    func extendSelection(by offset: Int) {
        guard !visibleIDs.isEmpty else { return }
        let index = currentID.flatMap { visibleIDs.firstIndex(of: $0) } ?? 0
        let next = min(max(index + offset, 0), visibleIDs.count - 1)
        extendSelection(to: visibleIDs[next])
    }

    // MARK: Seleção múltipla

    var isMultiSelecting: Bool { multiSelection.count > 1 }

    /// O card está selecionado (sozinho ou junto com outros)?
    func isSelected(_ id: PersistentIdentifier) -> Bool {
        isMultiSelecting ? multiSelection.contains(id) : id == currentID
    }

    /// Posição do card na seleção (1, 2, 3…), para mostrar a ordem de colagem.
    func selectionNumber(of id: PersistentIdentifier) -> Int? {
        guard isMultiSelecting, let index = multiSelection.firstIndex(of: id) else { return nil }
        return index + 1
    }

    /// Itens que as ações valem: a seleção, ou só o card atual.
    var targetIDs: [PersistentIdentifier] {
        if isMultiSelecting { return multiSelection }
        return currentID.map { [$0] } ?? []
    }

    /// ⌘+clique: põe o card na seleção ou tira dela.
    func toggleInSelection(_ id: PersistentIdentifier) {
        var list = multiSelection
        if list.isEmpty, let current = currentID { list = [current] }
        if let index = list.firstIndex(of: id) {
            list.remove(at: index)
        } else {
            list.append(id)
        }
        selectedID = id
        selectionAnchor = id
        setMultiSelection(list)
    }

    /// ⇧+clique e ⇧+setas: seleciona do ponto fixo até o card `id`, na ordem da tela.
    func extendSelection(to id: PersistentIdentifier) {
        let anchor = selectionAnchor.flatMap { visibleIDs.contains($0) ? $0 : nil } ?? currentID
        guard let anchor, let from = visibleIDs.firstIndex(of: anchor),
              let to = visibleIDs.firstIndex(of: id) else { return }
        selectionAnchor = anchor
        selectedID = id
        // Do ponto fixo até o card novo; se foi para a esquerda, a ordem segue o gesto.
        let range = from <= to ? Array(visibleIDs[from...to]) : Array(visibleIDs[to...from].reversed())
        setMultiSelection(range)
    }

    func selectAll() {
        guard !visibleIDs.isEmpty else { return }
        selectionAnchor = visibleIDs.first
        setMultiSelection(visibleIDs)
    }

    func clearMultiSelection() {
        if !multiSelection.isEmpty { multiSelection = [] }
    }

    /// Com um card só não há "seleção múltipla": volta ao modo normal nele.
    private func setMultiSelection(_ list: [PersistentIdentifier]) {
        if list.count > 1 {
            multiSelection = list
        } else {
            multiSelection = []
            if let only = list.first { selectedID = only }
        }
    }

    func prepareForShow() {
        multiSelection = []
        selectionAnchor = nil
        displayLimit = Self.pageSize
        search = ""
        selectedID = nil
        modal = nil
        renamingItemID = nil
        renamingPinboardID = nil
        isFilterOpen = false
        draggingItemID = nil
        toast = nil
        focusSearchRequest += 1
    }
}
