import AppKit
import ApplicationServices

/// Put an item on the clipboard and, if permission allows, paste into the frontmost app.
enum PasteService {
    /// - Parameter plainText: `true` pastes only text, without bold, colors, fonts...
    /// - Parameter moveToTop: `false` leaves history order unchanged (used by Stack).
    static func copy(_ item: ClipItem, plainText: Bool = false, moveToTop: Bool = true) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.kind {
        case .text, .link:
            pasteboard.setString(item.text, forType: .string)
            if !plainText {
                // The destination app chooses the richest format it understands.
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

        PasteboardMarkers.markRestored(pasteboard, sourceBundleID: Bundle.main.bundleIdentifier)
        ClipboardMonitor.shared.markOwnChange()
        // The used item moves to the top of history.
        if moveToTop { item.createdAt = .now }
    }

    /// Several items at once, in the given order.
    /// - Text and links become one text block, one per line (without formatting).
    /// - Images and files become separate items, so Finder, Mail and Slack
    ///   receive all of them.
    static func copy(_ items: [ClipItem]) {
        guard items.count > 1 else {
            if let item = items.first { copy(item) }
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(pasteboardWriters(for: items))
        PasteboardMarkers.markRestored(pasteboard, sourceBundleID: Bundle.main.bundleIdentifier)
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

    /// Simulating keystrokes in another app requires Accessibility permission
    /// (System Settings → Privacy & Security → Accessibility).
    static var canPasteDirectly: Bool {
        let trusted = AXIsProcessTrusted()
        if trusted { AccessibilityPermission.rememberGranted() }
        return trusted
    }

    /// Show the system permission prompt (or the outdated permission alert).
    /// - Parameter automatic: `true` when triggered by a paste attempt; the prompt
    ///   appears only once per app launch.
    static func requestPermission(automatic: Bool = false) {
        AccessibilityPermission.request(automatic: automatic)
    }

    /// Simulate ⌘V in the foreground app once the hidden shelf has handed keyboard
    /// focus back to it (see `FocusHandoff`).
    static func pasteWhenFocusReturns() {
        let clock = ContinuousClock()
        let start = clock.now
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // The shelf does not activate Prancheta, so the frontmost app is the destination.
        let targetPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let changeCount = NSPasteboard.general.changeCount
        Task { @MainActor in
            while true {
                // The Accessibility query can wait on a slow app: keep it off the main thread.
                let focusedPID = await Task.detached { FocusHandoff.focusedProcess() }.value
                // The shelf opened again during the wait: ⌘V would land in it.
                if PanelController.shared.isShown { return }
                switch FocusHandoff.decide(focusedPID: focusedPID, ownPID: ownPID,
                                           targetPID: targetPID,
                                           frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                           clipboardUnchanged: NSPasteboard.general.changeCount == changeCount,
                                           elapsed: clock.now - start) {
                case .send: return sendPasteShortcut()
                case .cancel: return // the destination or the clipboard changed
                case .wait: try? await Task.sleep(for: FocusHandoff.pollInterval)
                }
            }
        }
    }

    /// Simulate ⌘V in the foreground app.
    private static func sendPasteShortcut() {
        StackController.shared.lastOwnPaste = .now // not your own ⌘V: the stack does not advance
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey = PasteKey.commandV() // the key that types V in the current layout

        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cgAnnotatedSessionEventTap)
        keyUp?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
