import Observation
import SwiftData

/// Estado da barra de histórico: aba aberta, busca, item selecionado e
/// janelinha de edição aberta. Compartilhado entre a interface (SwiftUI) e o
/// controlador do painel (que trata o teclado).
@Observable
final class ShelfState {
    enum Board: Hashable {
        case history
        case favorites
        case pinboard(PersistentIdentifier)
    }

    enum Modal: Equatable {
        case rename(PersistentIdentifier)
        case edit(PersistentIdentifier)
        case newPinboard(addingItem: PersistentIdentifier?)
        case editPinboard(PersistentIdentifier)
        case confirmClear
        case newText
    }

    var board: Board = .history
    var search = "" {
        didSet { if search != oldValue { displayLimit = Self.pageSize } }
    }
    /// Quantos cards desenhar. Começa em 300 e cresce ao rolar até o fim: com
    /// milhares de itens, desenhar (e comparar) tudo a cada letra pesaria.
    var displayLimit = ShelfState.pageSize
    static let pageSize = 300
    var selectedID: PersistentIdentifier?
    /// Ids dos cards na tela, na ordem. A interface atualiza; o teclado usa.
    var visibleIDs: [PersistentIdentifier] = []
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
    }

    func prepareForShow() {
        displayLimit = Self.pageSize
        search = ""
        selectedID = nil
        modal = nil
        draggingItemID = nil
        toast = nil
        focusSearchRequest += 1
    }
}
