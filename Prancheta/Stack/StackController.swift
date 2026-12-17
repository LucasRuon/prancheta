import AppKit
import Observation
import SwiftData
import SwiftUI

/// Stack: a queue of items to paste in sequence.
///
/// With the stack active, every copy joins the end of the queue, and the clipboard
/// always holds the first item. Each ⌘V in any app pastes that
/// first item; immediately afterward, the stack advances and puts the next in its place.
@Observable
final class StackController {
    static let shared = StackController()

    private(set) var isActive = false
    /// Items in the order they will be pasted.
    private(set) var queue: [UUID] = []
    private(set) var canWatchPaste = false

    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var keyMonitor: Any?
    /// Time of the last ⌘V simulated by Prancheta itself (to avoid advancing the stack by mistake).
    @ObservationIgnored var lastOwnPaste = Date.distantPast

    private var context: ModelContext { Persistence.container.mainContext }

    // MARK: - Enable and disable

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

    // MARK: - Queue

    /// Add an item to the end of the queue (activating the stack if needed).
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

    /// Queue items that still exist (some may have been deleted from history).
    func items() -> [ClipItem] {
        guard !queue.isEmpty else { return [] }
        let ids = queue
        let descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { ids.contains($0.uuid) })
        let found = (try? context.fetch(descriptor)) ?? []
        let byID = Dictionary(uniqueKeysWithValues: found.map { ($0.uuid, $0) })
        return queue.compactMap { byID[$0] }
    }

    /// Put the first queue item on the clipboard.
    private func loadHead() {
        guard let head = items().first else { return }
        PasteService.copy(head, moveToTop: false)
    }

    /// After ⌘V: remove the first item and load the next. When the queue ends, close.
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

    // MARK: - Detect ⌘V in other apps

    /// A global monitor only observes keys (changes nothing). Requires
    /// Accessibility permission.
    private func startWatchingPaste() {
        stopWatchingPaste()
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(Shortcut.relevantFlags)
            guard event.keyCode == 9, flags.contains(.command), !flags.contains(.control) else { return }
            MainActor.assumeIsolated {
                guard let self, Date.now.timeIntervalSince(self.lastOwnPaste) > 0.5 else { return }
                // Wait for the destination app to read the clipboard before replacing it.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.advance() }
            }
        }
    }

    private func stopWatchingPaste() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    // MARK: - Window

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

    /// Height follows item count, anchored at the top right.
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

/// Window that never takes keyboard input: you keep typing in your app.
final class StackPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Accept the first click even when the window is inactive (so buttons work).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
