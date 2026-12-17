import AppKit
import SwiftData
import SwiftUI

/// Borderless panel that can receive keyboard input.
/// By default, borderless windows cannot become the "key window".
final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Show and hide the history shelf and perform actions on items.
///
/// The key to pasting into the right app: the panel is a `nonactivatingPanel`. It
/// receives keyboard input without activating Prancheta, so the app you were using
/// stays in front. Selecting an item hides the panel and sends ⌘V.
final class PanelController: NSObject, NSWindowDelegate {
    static let shared = PanelController()

    let state = ShelfState()
    private let preview = PreviewController()
    private var panel: ShelfPanel?
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    private var isHiding = false
    /// The view whose layer moves and fades; the window itself stays at its final frame (AD-007).
    private var content: NSView?
    /// Changes on every show and hide, so the end of an old animation does not act on a newer one.
    private var generation = 0
    /// Reduce Motion, read on every show and hide (the probe mode replaces it).
    var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Shelf height: the card plus space for tabs, search and margins.
    static let panelHeight: CGFloat = ClipCardView.size.height + 70
    private var panelHeight: CGFloat { Self.panelHeight }
    /// Distance from the shelf to the screen edges.
    private let screenMargin: CGFloat = 8

    private var context: ModelContext { Persistence.container.mainContext }

    func setup() {
        let panel = ShelfPanel(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar // above the Dock
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.appearance = NSAppearance(named: .darkAqua)
        // Appear in every Space, including over fullscreen apps.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.delegate = self

        let root = ShelfView(state: state, controller: self)
            .modelContainer(Persistence.container)
        // Content goes inside a container: the animated layer belongs to the content,
        // not the window root, so AppKit does not reset its transform.
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: panelHeight))
        container.wantsLayer = true
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = [] // the panel defines the size, not the content
        hosting.wantsLayer = true
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        self.panel = panel
        self.content = hosting
        // Hidden content is transparent: a window ordered front draws nothing until the open starts.
        setContentModel(offset: 0, opacity: 0)
    }

    // MARK: - Show and hide

    var isShown: Bool { (panel?.isVisible ?? false) && !isHiding }

    /// Access to the window for performance measurement mode.
    var panelForBenchmark: NSPanel? { panel }

    func toggle() {
        isShown ? hide() : show()
    }

    /// - Parameter chosenScreen: the screen to open on; by default, the one under the mouse.
    func show(on chosenScreen: NSScreen? = nil) {
        guard let panel, !isShown else { return }
        // Reopening during a close starts from where the content is now.
        let current = panel.isVisible ? contentPresentation : nil
        generation += 1
        let token = generation
        isHiding = false

        // Open on the screen containing the mouse, floating at the bottom with edge margins.
        let mouse = NSEvent.mouseLocation
        let screen = chosenScreen ?? NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let target = NSRect(x: screen.frame.minX + screenMargin,
                            y: screen.frame.minY + screenMargin,
                            width: screen.frame.width - screenMargin * 2,
                            height: panelHeight)

        state.canPasteDirectly = PasteService.canPasteDirectly
        // Settings → Privacy → "Show During Screen Sharing".
        panel.sharingType = AppSettings.showDuringScreenSharing ? .readOnly : .none
        // The current foreground app is where the item will be pasted.
        let front = NSWorkspace.shared.frontmostApplication
        state.targetAppName = front?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : front?.localizedName
        state.prepareForShow()

        // The window goes straight to its final frame; only the content layer moves, in
        // Core Animation, so a busy main thread cannot skip the motion.
        panel.setFrame(target, display: false)
        panel.alphaValue = 1 // the fade is the content layer's opacity
        // The window shadow is a stationary rectangle: hide it while the content moves.
        panel.hasShadow = false
        let motion = ShelfMotion.plan(.opening, height: Double(panelHeight), reduceMotion: reduceMotion(), from: current)
        animateContent(motion) { [weak self] in
            guard let self, self.generation == token else { return }
            panel.hasShadow = true
            panel.invalidateShadow()
        }
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
        WelcomeWindowController.shared.noteShortcutUsed()
    }

    func hide(animated: Bool = true) {
        guard let panel, isShown else { return }
        removeKeyMonitor()
        preview.hide()
        generation += 1
        let token = generation

        guard animated else {
            setContentModel(offset: 0, opacity: 0)
            panel.orderOut(nil)
            return
        }

        isHiding = true
        panel.hasShadow = false
        let motion = ShelfMotion.plan(.closing, height: Double(panelHeight), reduceMotion: reduceMotion(),
                                      from: contentPresentation)
        animateContent(motion) { [weak self] in
            // If the panel reopened during the animation, do not hide it.
            guard let self, self.generation == token else { return }
            self.isHiding = false
            panel.orderOut(nil)
        }
    }

    // MARK: - Content motion

    private static let moveKey = "shelfMove"
    private static let fadeKey = "shelfFade"

    /// Where the content is drawn now: distance below rest (points) and opacity.
    private var contentPresentation: (offset: Double, opacity: Double) {
        guard let layer = content?.layer else { return (0, 0) }
        let drawn = layer.presentation() ?? layer
        return (Double(-drawn.transform.m42), Double(drawn.opacity))
    }

    /// Put the content at a position and opacity with no animation.
    private func setContentModel(offset: Double, opacity: Double) {
        guard let layer = content?.layer else { return }
        layer.removeAnimation(forKey: Self.moveKey)
        layer.removeAnimation(forKey: Self.fadeKey)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DMakeTranslation(0, CGFloat(-offset), 0)
        layer.opacity = Float(opacity)
        CATransaction.commit()
    }

    /// Run a motion on the content layer. The layer keeps the end state as its model value,
    /// so a hidden shelf stays transparent and a new motion can start from the drawn values.
    /// The animations start when the run-loop turn commits, whatever the main thread did before.
    private func animateContent(_ motion: ShelfMotion, then completion: @escaping () -> Void) {
        guard let layer = content?.layer else { completion(); return }
        let timing = CAMediaTimingFunction(name: motion.timing == .easeOut ? .easeOut : .easeIn)
        let move = CABasicAnimation(keyPath: "transform.translation.y")
        move.fromValue = -motion.fromOffset
        move.toValue = -motion.toOffset
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = motion.fromOpacity
        fade.toValue = motion.toOpacity

        setContentModel(offset: motion.toOffset, opacity: motion.toOpacity)
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        for (animation, key) in [(move, Self.moveKey), (fade, Self.fadeKey)] {
            animation.duration = motion.duration
            animation.timingFunction = timing
            layer.add(animation, forKey: key)
        }
        CATransaction.commit()
    }

    #if DEBUG || DEV_TOOLS
    /// The moving content layer, for `Prancheta --test-shelf-animation`.
    var contentLayerForProbe: CALayer? { content?.layer }
    #endif

    /// Click outside the panel: close it.
    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    // MARK: - Keyboard

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Returning nil "consumes" the key; returning the event lets it continue.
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

    // MARK: - Scrolling

    /// The card row only scrolls horizontally. The mouse wheel (and the trackpad's
    /// vertical gesture) sends vertical scrolling, which the row ignores; only
    /// holding Shift made it move. Here, vertical scrolling over the row becomes
    /// horizontal scrolling without requiring Shift.
    private func installScrollMonitor() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.redirectVerticalScroll(event) else { return event }
            return nil
        }
    }

    /// Return `true` if the event was handled (scrolled the row horizontally).
    private func redirectVerticalScroll(_ event: NSEvent) -> Bool {
        // Already horizontal scrolling (Shift or two fingers sideways) follows the normal path.
        // With the filter popover open, scrolling belongs to it (the filter list): without
        // this, the wheel passed through the popover and moved the card row behind it.
        guard let panel, event.window === panel, state.modal == nil, !state.isFilterOpen,
              abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              let content = panel.contentView,
              let scrollView = Self.horizontalScrollView(in: content, atWindowPoint: event.locationInWindow)
        else { return false }
        // A regular wheel sends "lines"; a trackpad already sends points.
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 14
        Self.scroll(scrollView, byVerticalDelta: delta)
        return true
    }

    /// Move the row sideways: scrolling "down" (negative delta with
    /// natural scrolling) reveals items farther right, as Shift does.
    static func scroll(_ scrollView: NSScrollView, byVerticalDelta delta: CGFloat) {
        let clip = scrollView.contentView
        let maxX = max((scrollView.documentView?.frame.width ?? 0) - clip.bounds.width, 0)
        let x = min(max(clip.bounds.origin.x - delta, 0), maxX)
        clip.scroll(to: NSPoint(x: x, y: clip.bounds.origin.y))
        scrollView.reflectScrolledClipView(clip)
    }

    /// Find a horizontal-only scroll view under the point (the card row).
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

    /// Key codes for 1 through 9 in the number row.
    private static let digitKeys: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]

    func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(Shortcut.relevantFlags)
        let command = flags.contains(.command)

        // With a small editing window open, only Esc is ours; everything else is typing.
        if state.modal != nil {
            if event.keyCode == 53 { state.modal = nil; return true }
            return false
        }

        // Renaming inline: Esc cancels; the rest is typing (Enter confirms in the field).
        if state.renamingItemID != nil || state.renamingPinboardID != nil {
            if event.keyCode == 53 {
                state.renamingItemID = nil
                state.renamingPinboardID = nil
                return true
            }
            return false
        }

        // Filter popover open: Esc closes it.
        if state.isFilterOpen, event.keyCode == 53 {
            state.isFilterOpen = false
            return true
        }

        let plainModifier = AppSettings.plainTextModifier.flag
        let quickModifier = AppSettings.quickPasteModifier.flag

        // Previous / next pinboard (default ⌘← and ⌘→).
        if let next = AppSettings.shortcut(for: .nextBoard), next.matches(event) {
            switchBoard(by: 1)
            return true
        }
        if let previous = AppSettings.shortcut(for: .previousBoard), previous.matches(event) {
            switchBoard(by: -1)
            return true
        }

        // Quick paste (default ⌘1 through ⌘9).
        if let number = Self.digitKeys[event.keyCode], flags.contains(quickModifier),
           number <= state.visibleIDs.count,
           let item = item(for: state.visibleIDs[number - 1]) {
            paste(item, plainText: quickModifier != plainModifier && flags.contains(plainModifier))
            return true
        }

        // Search suggestions open: ↑ ↓ select, ↩/Tab accept, Esc closes.
        if state.suggestions != nil, flags.isEmpty {
            switch event.keyCode {
            case 125: state.moveSuggestion(by: 1); return true   // ↓
            case 126: state.moveSuggestion(by: -1); return true  // ↑
            case 48: state.acceptSuggestion(); return true // Tab
            // ↩ takes a value suggestion; a key suggestion ("type:") leaves ↩ to paste.
            case 36 where state.suggestions?.completesKey == false,
                 76 where state.suggestions?.completesKey == false:
                state.acceptSuggestion(); return true
            case 53: state.dismissSuggestions(); return true
            default: break
            }
        }

        switch event.keyCode {
        case 53: // Esc: close preview, then clear search, then close the shelf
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
        case 123 where !command: // ←  (⇧← extends selection)
            if flags.contains(.shift) { state.extendSelection(by: -1) } else { state.moveSelection(by: -1) }
            return true
        case 124 where !command: // →  (⇧→ extends selection)
            if flags.contains(.shift) { state.extendSelection(by: 1) } else { state.moveSelection(by: 1) }
            return true
        case 36, 76: // Return / Enter (with the plain-text modifier: without formatting)
            if state.isMultiSelecting {
                pasteSelection(plainText: flags.contains(plainModifier))
            } else if let item = currentItem {
                paste(item, plainText: flags.contains(plainModifier))
            }
            return true
        case 49 where state.search.isEmpty && flags.isEmpty: // Space
            togglePreview()
            return true
        case 51 where command || state.search.isEmpty: // ⌫ (with empty search) or ⌘⌫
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

    /// Move to the next (or previous) tab: history, favorites, pinboards.
    private func switchBoard(by offset: Int) {
        let pinboards = (try? context.fetch(FetchDescriptor<Pinboard>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let boards: [ShelfState.Board] = [.history, .favorites] + pinboards.map { .pinboard($0.persistentModelID) }
        let index = boards.firstIndex(of: state.board) ?? 0
        state.board = boards[(index + offset + boards.count) % boards.count]
        state.selectedID = nil
        state.clearMultiSelection()
    }

    // MARK: - Item actions

    var currentItem: ClipItem? { state.currentID.flatMap(item(for:)) }

    /// Items the action applies to: multiple selection, or just the current card.
    var selectedItems: [ClipItem] { state.targetIDs.compactMap(item(for:)) }

    func item(for id: PersistentIdentifier) -> ClipItem? {
        context.model(for: id) as? ClipItem
    }

    func pinboard(for id: PersistentIdentifier) -> Pinboard? {
        context.model(for: id) as? Pinboard
    }

    /// Paste (or only copy, depending on settings) the link without trackers.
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

    /// Copy the item and paste into the app that was in front.
    func paste(_ item: ClipItem, plainText: Bool = false) {
        let plain = plainText || AppSettings.alwaysPlainText

        // Settings → Paste Items → "To Clipboard": only copy.
        guard AppSettings.pasteDestination == .activeApp else {
            copy(item, plainText: plain)
            return
        }

        PasteService.copy(item, plainText: plain)
        save()
        SoundEffects.play()
        hide(animated: false)

        guard PasteService.canPasteDirectly else {
            // Without permission, the item stays copied and the system requests permission.
            PasteService.requestPermission(automatic: true)
            return
        }
        // Wait for focus to return to the other app before sending ⌘V.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            PasteService.sendPasteShortcut()
        }
    }

    /// Paste all selected items, in selection order.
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

    /// Copy all selected items without pasting.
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

    /// Delete all selected items; selection moves to the adjacent card.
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
        if let id = state.currentID, doomed.contains(id) { InteractiveLinkPreview.shared.stop() }
        state.clearMultiSelection()
        state.selectedID = next
        state.selectionAnchor = next
        items.forEach(context.delete)
        save()
        showToast(String(localized: "\(items.count) items deleted"))
    }

    func markFavorite(_ items: [ClipItem]) {
        for item in items where !item.isFavorite {
            item.isFavorite = true
            item.expiresAt = nil
        }
        save()
        showToast(String(localized: "\(items.count) items in Favorites"))
    }

    func pin(_ items: [ClipItem], to pinboard: Pinboard) {
        for item in items where !item.pinboards.contains(pinboard) {
            item.pinboards.append(pinboard)
            item.expiresAt = nil
        }
        save()
        showToast(String(localized: "\(items.count) items pinned to “\(pinboard.name)”"))
    }

    func addToStack(_ items: [ClipItem]) {
        items.forEach { StackController.shared.add($0) }
    }

    /// Only copy, without pasting.
    func copy(_ item: ClipItem, plainText: Bool = false) {
        PasteService.copy(item, plainText: plainText || AppSettings.alwaysPlainText)
        save()
        SoundEffects.play()
        hide()
    }

    /// Copy standalone text (e.g. text recognized in an image). It enters
    /// history as a new item.
    func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        SoundEffects.play()
        hide()
    }

    /// Save edited text. Stored formatting belonged to the old text, so discard it.
    func updateText(of item: ClipItem, to text: String) {
        let refresh = preview.isShown && state.currentID == item.persistentModelID && item.text != text
        LinkPreviewService.shared.invalidate(item)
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
        if refresh { refreshPreview() }
        if item.sensitiveKind == nil { LinkPreviewService.shared.fetchIfNeeded(item) }
    }

    /// "New Text Item" (⌘N): create a manually typed item.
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
        // Selection moves to the adjacent card, not back to the first.
        let id = item.persistentModelID
        if id == state.currentID, let index = state.visibleIDs.firstIndex(of: id) {
            InteractiveLinkPreview.shared.stop()
            let neighbors = state.visibleIDs
            state.selectedID = index + 1 < neighbors.count ? neighbors[index + 1]
                : (index > 0 ? neighbors[index - 1] : nil)
        }
        context.delete(item)
        save()
    }

    // MARK: - Preview

    func togglePreview() {
        if preview.isShown {
            preview.hide(cardFrame: selectedCardScreenFrame)
        } else {
            showPreview()
        }
    }

    /// Called when selection changes: preview follows the card.
    func refreshPreview() {
        guard preview.isShown else { return }
        showPreview()
    }

    /// The selected card in screen coordinates (the window counts from top to bottom).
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
        if item.isFavorite { item.expiresAt = nil } // favorites do not delete themselves
        save()
    }

    func toggle(_ item: ClipItem, in pinboard: Pinboard) {
        if let index = item.pinboards.firstIndex(of: pinboard) {
            item.pinboards.remove(at: index)
        } else {
            item.pinboards.append(pinboard)
            item.expiresAt = nil // pinned items do not delete themselves
        }
        save()
    }

    /// Pin to the pinboard (without removing if already there). Used when dropping a card onto a tab.
    func pin(_ item: ClipItem, to pinboard: Pinboard) {
        if !item.pinboards.contains(pinboard) {
            item.pinboards.append(pinboard)
            item.expiresAt = nil
            save()
        }
        showToast(String(localized: "Pinned to “\(pinboard.name)”"))
    }

    func markFavorite(_ item: ClipItem) {
        if !item.isFavorite { toggleFavorite(item) }
        showToast(String(localized: "Added to Favorites"))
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

    /// Create the pinboard already being edited in the tab bar ("Untitled"), as in Paste.
    func beginNewPinboard(adding item: ClipItem? = nil) {
        let count = (try? context.fetchCount(FetchDescriptor<Pinboard>())) ?? 0
        let pinboard = createPinboard(name: String(localized: "Untitled"),
                                      colorHex: PinboardPalette.colors[count % PinboardPalette.colors.count])
        if let item { toggle(item, in: pinboard) }
        state.board = .pinboard(pinboard.persistentModelID)
        state.renamingPinboardID = pinboard.persistentModelID
    }

    /// Confirm the name typed in the tab (empty keeps the current name).
    func finishRename(_ pinboard: Pinboard, to text: String) {
        guard state.renamingPinboardID == pinboard.persistentModelID else { return }
        state.renamingPinboardID = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { pinboard.name = trimmed }
        save()
    }

    /// Confirm the name typed in the card (empty restores the type name).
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
        context.delete(pinboard) // items remain in history
        save()
    }

    /// Delete history but keep favorites and items in pinboards.
    func clearHistory() {
        ClipboardMonitor.shared.clearHistory()
    }

    func revealInFinder(_ item: ClipItem) {
        NSWorkspace.shared.activateFileViewerSelecting(item.fileURLs)
        hide()
    }

    func openLink(_ item: ClipItem, open: (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        guard let url = item.linkURL, LinkSafety.isWebURL(url) else { return }
        hide()
        open(url)
    }

    /// Content delivered when a card is dragged to another app.
    func dragProvider(for item: ClipItem) -> NSItemProvider {
        // Dragging a selected card carries the entire selection (when it contains only texts and links).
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
