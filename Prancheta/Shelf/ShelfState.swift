import CoreGraphics
import Observation
import SwiftData

/// History shelf state: open tab, search, selected item and
/// open editing window. Shared between the interface (SwiftUI) and the
/// panel controller (which handles the keyboard).
@Observable
final class ShelfState {
    enum Board: Hashable {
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
    /// How many cards to draw. Starts at 300 and grows when scrolling to the end: with
    /// thousands of items, drawing (and comparing) everything on each keystroke would be expensive.
    var displayLimit = ShelfState.pageSize
    static let pageSize = 300
    var selectedID: PersistentIdentifier?
    /// Multiple-card selection, in paste order (the order in which
    /// they were chosen). Empty = only the selected card, as before.
    var multiSelection: [PersistentIdentifier] = []
    /// Fixed anchor for ⇧+click and ⇧+arrows.
    @ObservationIgnored var selectionAnchor: PersistentIdentifier?
    /// Selected card position in the shelf window (origin at the top
    /// left). Preview emerges from there; unobserved to avoid redrawing.
    @ObservationIgnored var selectedCardFrame: CGRect = .zero
    /// Card whose name is being edited inline in its header.
    var renamingItemID: PersistentIdentifier?
    /// Pinboard whose name is being edited in its tab.
    var renamingPinboardID: PersistentIdentifier?
    /// Popover with filters (type, app, board, date).
    var isFilterOpen = false
    /// App name → bundle id, for showing icons in filters.
    var knownAppBundles: [String: String] = [:]
    /// IDs of onscreen cards, in order. The interface updates them; the keyboard uses them.
    var visibleIDs: [PersistentIdentifier] = [] {
        didSet {
            // Cards no longer onscreen (changed search, deleted item) leave the selection.
            guard !multiSelection.isEmpty else { return }
            let visible = Set(visibleIDs)
            let kept = multiSelection.filter(visible.contains)
            if kept.count != multiSelection.count { setMultiSelection(kept) }
        }
    }
    var modal: Modal?
    var canPasteDirectly = false
    /// Name of the app where the item will be pasted ("Paste to Ghostty").
    var targetAppName: String?
    /// Changing this number asks the interface to focus search.
    var focusSearchRequest = 0
    /// Card being dragged (to identify what was dropped onto a tab).
    var draggingItemID: PersistentIdentifier?
    /// Brief notice in the shelf footer ("Pinned to Useful links").
    var toast: String?
    /// App names in history (for `app:` search suggestions).
    var knownApps: [String] = []

    /// Highlighted suggestion in the list (↑ ↓ change it).
    var suggestionIndex = 0
    /// Esc closes the list; it returns when search changes.
    var suggestionsDismissedFor: String?

    /// Suggestions for the final query word (`app:`, `tipo:`, `data:`).
    var suggestions: SearchQuery.Suggestions? {
        guard suggestionsDismissedFor != search else { return nil }
        return SearchQuery.suggestions(for: search, apps: knownApps, language: .current)
    }

    func moveSuggestion(by offset: Int) {
        guard let count = suggestions?.options.count, count > 0 else { return }
        suggestionIndex = (suggestionIndex + offset + count) % count
    }

    /// Use the highlighted suggestion.
    func acceptSuggestion() {
        guard let options = suggestions?.options, !options.isEmpty else { return }
        apply(suggestion: options[min(suggestionIndex, options.count - 1)])
    }

    func dismissSuggestions() {
        suggestionsDismissedFor = search
    }

    /// Replace the word being typed with the selected suggestion.
    func apply(suggestion option: String) {
        guard let suggestions else { return }
        search = String(search.dropLast(suggestions.replacing.count)) + option
        suggestionIndex = 0
        focusSearchRequest += 1
    }

    /// Is the `raw` filter (e.g. `tipo:imagem`) in the query?
    func hasFilter(_ raw: String) -> Bool {
        SearchQuery.tokenize(search).contains { SearchQuery.sameFilter($0, raw) }
    }

    /// Toggle a filter by writing (or removing) its query fragment.
    func toggleFilter(_ raw: String) {
        var tokens = SearchQuery.tokenize(search)
        if let index = tokens.firstIndex(where: { SearchQuery.sameFilter($0, raw) }) {
            tokens.remove(at: index)
        } else {
            tokens.append(raw)
        }
        search = tokens.isEmpty ? "" : tokens.joined(separator: " ") + " "
    }

    /// Remove a filter (by clicking its tag).
    func remove(filter: SearchQuery.Filter) {
        search = search.replacingOccurrences(of: filter.raw, with: "")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        if !search.isEmpty { search += " " }
        focusSearchRequest += 1
    }

    /// The selected item; if none (or it left the screen), the first.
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

    /// ⇧+arrows: extend selection to the adjacent card.
    func extendSelection(by offset: Int) {
        guard !visibleIDs.isEmpty else { return }
        let index = currentID.flatMap { visibleIDs.firstIndex(of: $0) } ?? 0
        let next = min(max(index + offset, 0), visibleIDs.count - 1)
        extendSelection(to: visibleIDs[next])
    }

    // MARK: Multiple selection

    var isMultiSelecting: Bool { multiSelection.count > 1 }

    /// Is the card selected (alone or with others)?
    func isSelected(_ id: PersistentIdentifier) -> Bool {
        isMultiSelecting ? multiSelection.contains(id) : id == currentID
    }

    /// Card position in selection (1, 2, 3…), to show paste order.
    func selectionNumber(of id: PersistentIdentifier) -> Int? {
        guard isMultiSelecting, let index = multiSelection.firstIndex(of: id) else { return nil }
        return index + 1
    }

    /// Items actions apply to: the selection, or just the current card.
    var targetIDs: [PersistentIdentifier] {
        if isMultiSelecting { return multiSelection }
        return currentID.map { [$0] } ?? []
    }

    /// ⌘+click: add the card to selection or remove it.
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

    /// ⇧+click and ⇧+arrows: select from the fixed anchor to card `id`, in onscreen order.
    func extendSelection(to id: PersistentIdentifier) {
        let anchor = selectionAnchor.flatMap { visibleIDs.contains($0) ? $0 : nil } ?? currentID
        guard let anchor, let from = visibleIDs.firstIndex(of: anchor),
              let to = visibleIDs.firstIndex(of: id) else { return }
        selectionAnchor = anchor
        selectedID = id
        // From the fixed anchor to the new card; when moving left, order follows the gesture.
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

    /// One card is not "multiple selection": return to normal mode on it.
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
