import SwiftData
import SwiftUI

/// The entire shelf: tabs and search above, cards below.
struct ShelfView: View {
    @Bindable var state: ShelfState
    let controller: PanelController

    /// How many recent items @Query keeps. Loading the entire table (16,000
    /// items: 280 ms and ~400 MB) on every change froze the app; the window costs
    /// about 20 ms and does not grow with history.
    private static let windowSize = 1500

    // @Query fetches from the database and redraws automatically when something changes.
    @Query private var recent: [ClipItem]
    @Query(sort: \Pinboard.createdAt) private var pinboards: [Pinboard]

    /// Full history and favorites, loaded only when needed (search,
    /// scrolling beyond the window, Favorites tab) and discarded on each save.
    @State private var fullCache = ItemCache(descriptor: {
        FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
    })
    @State private var favoritesCache = ItemCache(descriptor: {
        FetchDescriptor<ClipItem>(predicate: #Predicate { $0.isFavorite },
                                  sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
    })
    /// Changes on each save, so the list redraws with fresh caches.
    @State private var saveCount = 0

    @FocusState private var searchFocused: Bool

    // Settings affecting what appears in menus and cards.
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

    /// The window is full: there may be more items beyond it.
    private var windowIsTruncated: Bool { recent.count >= Self.windowSize }

    /// Only load full history when searching or scrolling to the end of the window.
    private var needsFullSet: Bool {
        windowIsTruncated && (!state.search.isEmpty || state.displayLimit >= Self.windowSize - 10)
    }

    private var allItems: [ClipItem] {
        if needsFullSet { return fullCache.items() }
        fullCache.release() // back to normal use: release memory
        return recent
    }

    private var plainModifier: ModifierChoice { ModifierChoice(rawValue: plainTextModifier) ?? .shift }
    private var quickModifier: ModifierChoice { ModifierChoice(rawValue: quickPasteModifier) ?? .command }

    var body: some View {
        let _ = saveCount // new save: rebuild the list with fresh caches
        let matches = filteredItems
        let items = Array(matches.prefix(state.displayLimit))
        let hasMore = matches.count > items.count

        VStack(spacing: 12) {
            topBar
                .zIndex(1) // search suggestions above the cards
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
            // Apps appearing in recent history, from most to least used.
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
            state.suggestionIndex = 0 // new list starts at the first item
        }
        .onChange(of: state.focusSearchRequest) {
            searchFocused = true
        }
        .onChange(of: state.modal == nil) { _, isClosed in
            if isClosed { searchFocused = true }
        }
    }

    /// Card dropped onto a tab: apply the action to the card being dragged.
    private func dropDraggedItem(_ action: (ClipItem) -> Void) -> Bool {
        defer { state.draggingItemID = nil }
        guard let id = state.draggingItemID, let item = controller.item(for: id) else { return false }
        // Dragging a card in a multiple selection carries all selected cards.
        if state.isMultiSelecting, state.multiSelection.contains(id) {
            controller.selectedItems.forEach(action)
        } else {
            action(item)
        }
        return true
    }

    /// Bottom strip when several cards are selected: count and available actions.
    @ViewBuilder
    private var selectionBar: some View {
        if state.isMultiSelecting, state.toast == nil {
            HStack(spacing: 10) {
                Text("\(state.multiSelection.count) selected")
                    .font(.system(size: 12, weight: .semibold))
                Text("↩ paste   ⌘C copy   ⌫ delete   esc cancel")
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

    // MARK: - Filter

    private var filteredItems: [ClipItem] {
        let base: [ClipItem]
        switch state.board {
        case .history:
            base = allItems
        case .favorites:
            base = windowIsTruncated ? favoritesCache.items() : recent.filter(\.isFavorite)
        case .pinboard(let id):
            base = (pinboards.first { $0.persistentModelID == id }?.items ?? [])
                .sorted { $0.createdAt > $1.createdAt }
        }

        // Search with filters: app:, tipo:, data: and words or "phrases".
        let query = SearchQuery.parse(state.search, language: .current)
        guard !query.isEmpty else { return base }
        return base.filter { query.matches($0) }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Spacer()

            searchField
            filterButton
            filterChips

            BoardTab(title: String(localized: "Clipboard"), systemImage: "clock",
                     isSelected: state.board == .history) { state.board = .history }
            BoardTab(title: String(localized: "Favorites"), systemImage: "star.fill",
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
                        Button("Rename") { state.renamingPinboardID = id }
                        Menu("Color") {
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
                        Button("Delete Pinboard", role: .destructive) { controller.deletePinboard(pinboard) }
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
            .help("New Pinboard")

            Spacer()

            if !state.canPasteDirectly {
                Button { PasteService.requestPermission() } label: {
                    Label("Allow Direct Paste", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.orange)
                .help("Without the Accessibility permission, the item is only copied (you paste with ⌘V).")
            }

            // Regular button + NSMenu: SwiftUI's `Menu` only responded to clicks directly
            // on the three dots (about 14 pt) and is unstable in this panel.
            Button { showMainMenu() } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Prancheta Menu")
        }
        .padding(.horizontal, 20)
    }

    /// The ⋯ button menu: opened as an NSMenu at the mouse position.
    private func showMainMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(NSMenuItem.action(String(localized: "About Prancheta")) {
            controller.hide(animated: false)
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(nil)
        })
        menu.addItem(NSMenuItem.action(String(localized: "Welcome and Tips")) { WelcomeWindowController.shared.show() })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem.action(String(localized: "New Text Item"), key: "n") { state.modal = .newText })
        menu.addItem(NSMenuItem.action(String(localized: "Settings…"), key: ",") { SettingsWindowController.shared.show() })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem.action(StackController.shared.isActive ? String(localized: "Close Stack") : String(localized: "Open Stack")) {
            controller.hide(animated: false)
            StackController.shared.toggle()
        })
        menu.addItem(PauseMenu.makeMenuItem())
        menu.addItem(NSMenuItem.action(String(localized: "Clear History…")) { state.modal = .confirmClear })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem.action(String(localized: "Quit Prancheta"), key: "q") { NSApp.terminate(nil) })

        // Outside a view (`in: nil`), the point uses screen coordinates.
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search  (app:  type:  date:)", text: $state.search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .frame(width: 200)
                .help("Filters: app:slack · type:image, link, text, file, sensitive · date:today, yesterday, week, month or 12/12 · \"exact phrase\". ↑ ↓ pick a suggestion, Tab completes a key, ↩ uses a value.")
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

    /// Button that opens the filter popover.
    private var filterButton: some View {
        let active = !SearchQuery.parse(state.search, language: .current).filters.isEmpty
        return Button { state.isFilterOpen.toggle() } label: {
            Image(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .font(.system(size: 15))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Color.accentColor : .secondary)
        .help("Filter by type, app, pinboard and date")
        .anchorPreference(key: FilterButtonAnchor.self, value: .bounds) { $0 }
    }

    /// Filter popover, anchored below the button, with a background that closes on outside clicks.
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

    /// Recognized filter tags; clicking removes the filter.
    @ViewBuilder
    private var filterChips: some View {
        let filters = SearchQuery.parse(state.search, language: .current).filters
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
            .help("Remove this filter")
        }
    }

    /// Suggestion list below search (Tab chooses the first).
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
                                Text(verbatim: suggestions.completesKey ? "⇥" : "↩").font(.system(size: 10)).foregroundStyle(.tertiary)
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
                            // One gesture only: two click gestures together prevent dragging.
                            .onTapGesture {
                                let event = NSApp.currentEvent
                                let flags = event?.modifierFlags.intersection(Shortcut.relevantFlags) ?? []
                                if flags.contains(.command) {
                                    state.toggleInSelection(id)      // ⌘+click: add or remove
                                } else if flags.contains(.shift) {
                                    state.extendSelection(to: id)    // ⇧+click: select the range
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
                                // Near the end of drawn content: load more.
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
            if items.isEmpty {
                emptyState
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        let message: String = if !state.search.isEmpty {
            String(localized: "Nothing found for “\(state.search)”")
        } else {
            switch state.board {
            case .history: String(localized: "Copy something and it shows up here")
            case .favorites: String(localized: "Right-click a card and choose Favorite")
            case .pinboard: String(localized: "Right-click a card and choose Pin")
            }
        }
        Text(message)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
    }

    /// Right-click menu on a card belonging to a multiple selection.
    @ViewBuilder
    private var selectionMenu: some View {
        let count = state.multiSelection.count
        if pasteDestination == PasteDestination.clipboard.rawValue {
            Button("Copy \(count) Items to Clipboard") { controller.pasteSelection() }
        } else {
            Button("Paste \(count) Items to \(state.targetAppName ?? String(localized: "the front app"))") { controller.pasteSelection() }
        }
        Button("Copy \(count) Items") { controller.copySelection() }

        Divider()

        Menu("Pin") {
            ForEach(pinboards) { pinboard in
                Button(pinboard.name) { controller.pin(controller.selectedItems, to: pinboard) }
            }
        }
        .disabled(pinboards.isEmpty)
        Button("Add to Stack") { controller.addToStack(controller.selectedItems) }
        Button("Favorite") { controller.markFavorite(controller.selectedItems) }

        Divider()

        Button("Delete \(count) Items", role: .destructive) { state.modal = .confirmDeleteSelection }
        Button("Clear Selection") { state.clearMultiSelection() }
    }

    /// Right-click menu, in the same order as Paste. Shortcuts shown
    /// on the right work with the shelf open (see `PanelController.handleKey`).
    @ViewBuilder
    private func cardMenu(for item: ClipItem) -> some View {
        let id = item.persistentModelID
        let isTextual = item.kind == .text || item.kind == .link

        if pasteDestination == PasteDestination.clipboard.rawValue {
            Button("Copy to Clipboard") { controller.paste(item) }
                .keyboardShortcut(.return, modifiers: [])
        } else {
            Button("Paste to \(state.targetAppName ?? String(localized: "the front app"))") { controller.paste(item) }
                .keyboardShortcut(.return, modifiers: [])
        }
        if isTextual {
            Button("Paste as Plain Text") { controller.paste(item, plainText: true) }
                .keyboardShortcut(.return, modifiers: plainModifier.eventModifiers)
        }
        if item.kind == .link, LinkCleaner.trackerCount(item.text) > 0 {
            if pasteDestination == PasteDestination.clipboard.rawValue {
                Button("Copy Clean Link") { controller.pasteCleanLink(item) }
            } else {
                Button("Paste Clean Link") { controller.pasteCleanLink(item) }
            }
        }
        Button("Copy") { controller.copy(item) }
            .keyboardShortcut("c")

        Divider()

        if isTextual {
            Button("Edit") { state.modal = .edit(id) }
                .keyboardShortcut("e")
        }
        Button("Rename") { state.renamingItemID = id }
            .keyboardShortcut("r")
        Button("Delete", role: .destructive) { controller.delete(item) }
            .keyboardShortcut(.delete, modifiers: [])

        Divider()

        Menu("Pin") {
            ForEach(pinboards) { pinboard in
                Toggle(pinboard.name, isOn: Binding(
                    get: { item.pinboards.contains(pinboard) },
                    set: { _ in controller.toggle(item, in: pinboard) }
                ))
            }
            if !pinboards.isEmpty { Divider() }
            Button("New Pinboard…") { controller.beginNewPinboard(adding: item) }
        }
        Button("Add to Stack") { StackController.shared.add(item) }
        if item.isFavorite {
            Button("Remove from Favorites") { controller.toggleFavorite(item) }
        } else {
            Button("Favorite") { controller.toggleFavorite(item) }
        }
        if case .pinboard(let boardID) = state.board, let pinboard = controller.pinboard(for: boardID) {
            Button("Remove from “\(pinboard.name)”") { controller.toggle(item, in: pinboard) }
        }

        Divider()

        Button("Preview") {
            state.selectedID = id
            controller.togglePreview()
        }
        .keyboardShortcut(.space, modifiers: [])
        shareMenu(for: item)
        if let ocrText = item.ocrText {
            Button("Copy Text from Image") { controller.copyText(ocrText) }
        }
        if item.kind == .link {
            Button("Open in Browser") { controller.openLink(item) }
        }
        if item.kind == .file {
            Button("Show in Finder") { controller.revealInFinder(item) }
        }
    }

    /// "Share" with the system submenu (AirDrop, Messages, Mail...).
    @ViewBuilder
    private func shareMenu(for item: ClipItem) -> some View {
        switch item.kind {
        case .text:
            ShareLink("Share", item: item.text)
        case .link:
            if let url = item.linkURL { ShareLink("Share", item: url) }
        case .image:
            if let url = Thumbnails.temporaryFile(for: item) { ShareLink("Share", item: url) }
        case .file:
            ShareLink("Share", items: item.fileURLs)
        }
    }

    // MARK: - Editing windows

    /// Editors open inside the panel itself, rather than in separate windows:
    /// a new window would take focus away from the panel and close it.
    @ViewBuilder
    private var modalLayer: some View {
        if let modal = state.modal {
            ZStack {
                Color.black.opacity(0.45)
                    .onTapGesture { closeModal() }

                switch modal {
                case .edit(let id):
                    if let item = controller.item(for: id) {
                        EditTextView(title: "Edit text", initialText: item.text,
                                     onSave: { text in
                                         controller.updateText(of: item, to: text)
                                         closeModal()
                                     },
                                     onCancel: closeModal)
                    }
                case .newText:
                    EditTextView(title: "New text item", initialText: "",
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

/// Top bar tab (history, favorites or pinboard).
struct BoardTab: View {
    let title: String
    var systemImage: String?
    var dotColor: Color?
    let isSelected: Bool
    /// The name is being typed in the tab itself.
    var isEditing = false
    var onRename: (String) -> Void = { _ in }
    /// If set, the tab accepts cards dropped onto it.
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

    /// Tab being edited: color circle, field with selected name and highlight ring.
    private var editingTab: some View {
        HStack(spacing: 6) {
            if let dotColor { Circle().fill(dotColor).frame(width: 9, height: 9) }
            InlineNameField(initialText: title, placeholder: String(localized: "Pinboard name"),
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
        // Hover preview: a lighter highlight than the active tab's.
        return isHovering ? Color.white.opacity(0.09) : .clear
    }
}

/// "Pause Prancheta" submenu, used in the menu bar and the shelf's ⋯ menu.
struct PauseMenu: View {
    var body: some View {
        let monitor = ClipboardMonitor.shared
        Menu(Self.title(for: monitor)) {
            if monitor.isPaused {
                Button("Resume Now") { monitor.resume() }
                Divider()
            }
            Button("For 5 Minutes") { monitor.pause(for: 5 * 60) }
            Button("For 15 Minutes") { monitor.pause(for: 15 * 60) }
            Button("For 1 Hour") { monitor.pause(for: 60 * 60) }
            Button("Until I Resume") { monitor.pause(for: nil) }
        }
    }

    static func title(for monitor: ClipboardMonitor) -> String {
        guard let until = monitor.pausedUntil else { return String(localized: "Pause Prancheta") }
        if until == .distantFuture { return String(localized: "Paused") }
        return String(localized: "Paused until \(until.formatted(date: .omitted, time: .shortened))")
    }

    /// The same submenu, in AppKit, for the ⋯ button menu.
    static func makeMenuItem() -> NSMenuItem {
        let monitor = ClipboardMonitor.shared
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        if monitor.isPaused {
            submenu.addItem(NSMenuItem.action(String(localized: "Resume Now")) { monitor.resume() })
            submenu.addItem(.separator())
        }
        submenu.addItem(NSMenuItem.action(String(localized: "For 5 Minutes")) { monitor.pause(for: 5 * 60) })
        submenu.addItem(NSMenuItem.action(String(localized: "For 15 Minutes")) { monitor.pause(for: 15 * 60) })
        submenu.addItem(NSMenuItem.action(String(localized: "For 1 Hour")) { monitor.pause(for: 60 * 60) })
        submenu.addItem(NSMenuItem.action(String(localized: "Until I Resume")) { monitor.pause(for: nil) })

        let item = NSMenuItem(title: title(for: monitor), action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }
}

/// Store an NSMenu item's closure (AppKit only knows target/action).
private final class MenuAction: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func run() { handler() }
}

extension NSMenuItem {
    /// Menu item that executes a closure. AppKit's `target` is not retained,
    /// so the action is stored in `representedObject`.
    static func action(_ title: String, key: String = "", handler: @escaping () -> Void) -> NSMenuItem {
        let action = MenuAction(handler)
        let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: key)
        item.target = action
        item.representedObject = action
        return item
    }
}

/// Query result cached until a save occurs. Kept outside observable
/// @State: loading inside `body` must not trigger a redraw.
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

/// Filter button position, for anchoring the popover.
struct FilterButtonAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>?
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Colored dot for menus (an image that is not a "template" and keeps its color).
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
