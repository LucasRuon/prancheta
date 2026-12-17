#if DEBUG || DEV_TOOLS
import AppKit
import AppIntents

/// `Prancheta --test-shelf-animation [first-open]`: opens and closes the real shelf on the
/// real screen and reads every frame of each animation (feature shelf-open-animation).
///
/// A sample is one reading, on each display refresh, of the content layer as drawn
/// (`presentation()`: distance below rest and opacity) and of the panel (frame, shadow,
/// visibility). Prints `✅ <label>` or `❌ <label>  (<detail>)` per assertion and exits 1
/// if any fails. Never pastes and never touches the clipboard.
final class ShelfAnimationProbe: NSObject {
    struct Sample {
        let offset: Double
        let opacity: Double
        let frame: NSRect
        let hasShadow: Bool
        let isVisible: Bool
        /// False while the last change to the layer is not committed yet: the screen still
        /// shows the previous state, so the reading says nothing about what is drawn.
        let isCommitted: Bool
    }

    private let controller = PanelController.shared
    private var samples: [Sample] = []
    private var results: [(ok: Bool, label: String, detail: String)] = []
    /// Every sample taken while an open or close ran, for the shadow check.
    private var motionSamples: [Sample] = []
    /// Opens whose frames must all equal the frame the shelf rests at.
    private var frameProblems: [String] = []
    private var frameOpens = 0

    private var height: Double { Double(PanelController.panelHeight) }
    /// Where an open starts: 30 % of the shelf height below rest.
    private var startOffset: Double { 0.3 * height }

    static func start(firstOpenOnly: Bool) {
        let probe = ShelfAnimationProbe()
        PanelController.shared.setup()
        Task { @MainActor in
            // Let launch finish, as when a person presses the shortcut after startup.
            try? await Task.sleep(for: .seconds(1))
            let passed = firstOpenOnly ? await probe.firstOpen() : await probe.runAll()
            exit(passed ? 0 : 1)
        }
    }

    // MARK: - Sampling

    private var panel: NSPanel? { controller.panelForBenchmark }

    private func current() -> Sample {
        let layer = controller.contentLayerForProbe
        let drawn = layer?.presentation() ?? layer
        // Core Animation gives an added animation its start time when it commits.
        let pending = layer?.animationKeys()?.contains { layer?.animation(forKey: $0)?.beginTime == 0 } ?? false
        return Sample(offset: Double(-(drawn?.transform.m42 ?? 0)),
                      opacity: Double(drawn?.opacity ?? 0),
                      frame: panel?.frame ?? .zero,
                      hasShadow: panel?.hasShadow ?? true,
                      isVisible: panel?.isVisible ?? false,
                      isCommitted: !pending)
    }

    @objc private func tick(_ link: CADisplayLink) {
        samples.append(current())
    }

    private func screenForNextOpen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    /// Run an action and sample every display refresh of `screen` for `seconds`.
    private func record(on screen: NSScreen? = nil, for seconds: Double = 0.3,
                        _ action: () -> Void) async -> [Sample] {
        samples = []
        let link = (screen ?? panel?.screen ?? screenForNextOpen())
            .displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        action()
        try? await Task.sleep(for: .seconds(seconds))
        link.invalidate()
        let taken = samples
        motionSamples += taken.filter { $0.isVisible && !Self.atRest($0) }
        return taken
    }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private static func atRest(_ sample: Sample) -> Bool {
        abs(sample.offset) <= 0.5 && sample.opacity >= 0.999
    }

    private static func distinct(_ values: [Double]) -> Int {
        Set(values.map { ($0 * 100).rounded() }).count
    }

    // MARK: - Assertions

    private func report(_ ok: Bool, _ label: String, _ detail: @autoclosure () -> String = "") {
        results.append((ok, label, ok ? "" : detail()))
    }

    /// C2: the first visible frame is at least 20 % of the height below rest or at most
    /// 0.3 opaque; 5+ distinct frames lie between the start and rest (more than 0.5 pt from each).
    private func openFrames(_ samples: [Sample]) -> (startsLow: Bool, intermediate: Int, detail: String) {
        let visible = samples.filter { $0.isVisible && $0.isCommitted }
        guard let first = visible.first else { return (false, 0, "never visible") }
        let startsLow = first.offset >= 0.2 * height || first.opacity <= 0.3
        let between = visible.map(\.offset).filter { $0 > 0.5 && $0 < startOffset - 0.5 }
        let detail = String(format: "first offset %.1f opacity %.2f; %d between of %d visible frames",
                            first.offset, first.opacity, Self.distinct(between), visible.count)
        return (startsLow, Self.distinct(between), detail)
    }

    private var lastOpenDetail = ""

    private func opensAnimate(_ samples: [Sample]) -> Bool {
        let frames = openFrames(samples)
        lastOpenDetail = frames.detail
        return frames.startsLow && frames.intermediate >= 5
    }

    /// C8: every frame of an open is the frame the shelf rests at.
    private func noteFrames(of samples: [Sample], name: String) {
        guard let rest = panel?.frame else { return }
        frameOpens += 1
        let moved = samples.filter { $0.isVisible && $0.frame != rest }
        if !moved.isEmpty { frameProblems.append("\(name): \(moved.count) frames at \(moved[0].frame), rest \(rest)") }
    }

    private func restState() -> String {
        let now = current()
        return String(format: "visible %@ offset %.2f opacity %.3f shown %@", String(now.isVisible), now.offset,
                      now.opacity, String(controller.isShown))
    }

    private func isAtRestShown() -> Bool {
        let now = current()
        return now.isVisible && Self.atRest(now) && controller.isShown
    }

    /// C11: 3+ distinct frames between rest and the end of the close while visible, then hidden.
    private func closeFrames(_ samples: [Sample]) -> (count: Int, hidden: Bool) {
        let between = samples.filter { $0.isVisible && $0.isCommitted && $0.offset > 0.5 && $0.offset < startOffset - 0.5 }
        return (Self.distinct(between.map(\.offset)), !(panel?.isVisible ?? true))
    }

    private func closeQuietly() async {
        controller.hide(animated: false)
        await wait(0.05)
    }

    private func press(_ characters: String, keyCode: UInt16) {
        guard let panel, let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode) else { return }
        NSApp.postEvent(event, atStart: false)
    }

    private var searchIsFocused: Bool {
        (panel?.firstResponder as? NSTextView)?.isFieldEditor == true
    }

    // MARK: - First open of a fresh process (C4, run 20 times by the script)

    private func firstOpen() async -> Bool {
        let taken = await record(on: screenForNextOpen()) { controller.toggle() }
        let frames = openFrames(taken)
        let ok = frames.startsLow && frames.intermediate >= 5
        print("first-open: \(ok ? "pass" : "fail")  (\(frames.detail))")
        return ok
    }

    // MARK: - Scenarios

    private func runAll() async -> Bool {
        // C18 before anything replaces the source.
        let system = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        report(controller.reduceMotion() == system, "default reduce motion source is system",
               "source \(controller.reduceMotion()), system \(system)")
        // The rest of the run measures the sliding motion whatever the Mac is set to.
        let systemSource = controller.reduceMotion
        controller.reduceMotion = { false }

        await plainOpen()
        await shortcutClose()
        await busyMainThread()
        await escClose()
        await clickOutsideClose()
        await keyDuringOpen()
        await shortcutsOpen()
        await reopenDuringClose()
        await quickToggles()
        await conditions()
        await reduceMotion()
        controller.reduceMotion = systemSource

        let ghost = motionSamples.filter(\.hasShadow)
        report(!motionSamples.isEmpty && ghost.isEmpty, "no window shadow while moving",
               "\(ghost.count) of \(motionSamples.count) moving frames had a shadow")
        report(frameOpens > 0 && frameProblems.isEmpty, "window frame fixed while moving",
               frameProblems.prefix(2).joined(separator: "; "))

        await instantCloses()

        for result in results {
            print((result.ok ? "✅ " : "❌ ") + result.label + (result.ok ? "" : "  (\(result.detail))"))
        }
        return results.allSatisfy(\.ok)
    }

    /// C2, C7 (shadow at rest), C8.
    private func plainOpen() async {
        let taken = await record(on: screenForNextOpen()) { controller.toggle() }
        let frames = openFrames(taken)
        report(frames.startsLow, "open: first frame starts low", frames.detail)
        report(frames.intermediate >= 5, "open: 5+ intermediate frames", frames.detail)
        report(isAtRestShown(), "open: ends at rest, opacity 1", restState())
        report(panel?.hasShadow == true, "shadow back at rest", "hasShadow \(String(describing: panel?.hasShadow))")
        noteFrames(of: taken, name: "plain open")
    }

    /// C11 (⇧⌘V) and C9.
    private func shortcutClose() async {
        let taken = await record { controller.toggle() }
        let close = closeFrames(taken)
        report(close.count >= 3 && close.hidden, "shortcut close: 3+ frames, then hidden",
               "\(close.count) frames between, hidden \(close.hidden)")
        let model = controller.contentLayerForProbe?.opacity
        report(!(panel?.isVisible ?? true) && model == 0, "hidden shelf content is transparent",
               "visible \(String(describing: panel?.isVisible)), model opacity \(String(describing: model))")
    }

    /// C3: the main thread is blocked for 300 ms in the same run-loop turn as `toggle()`.
    private func busyMainThread() async {
        let taken = await record(on: screenForNextOpen(), for: 0.6) {
            controller.toggle()
            let end = Date().addingTimeInterval(0.3)
            while Date() < end {}
        }
        let frames = openFrames(taken)
        report(frames.startsLow, "busy main thread: first frame starts low", frames.detail)
        report(frames.intermediate >= 5 && isAtRestShown(), "busy main thread: 5+ intermediate frames",
               frames.detail + "; at the end " + restState())
        noteFrames(of: taken, name: "busy open")
        await closeQuietly()
    }

    /// C11 (Esc with an empty search).
    private func escClose() async {
        _ = await record(on: screenForNextOpen()) { controller.toggle() }
        let empty = controller.state.search.isEmpty
        let taken = await record { press("\u{1B}", keyCode: 53) }
        let close = closeFrames(taken)
        report(empty && close.count >= 3 && close.hidden, "Esc close: 3+ frames, then hidden",
               "search empty \(empty), \(close.count) frames between, hidden \(close.hidden)")
        await closeQuietly()
    }

    /// C11 (click outside: the panel resigns key to another window).
    private func clickOutsideClose() async {
        _ = await record(on: screenForNextOpen()) { controller.toggle() }
        let other = ProbeKeyPanel(contentRect: NSRect(x: 0, y: 0, width: 20, height: 20),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        other.alphaValue = 0
        other.ignoresMouseEvents = true
        let wasKey = panel?.isKeyWindow == true
        let taken = await record { other.makeKeyAndOrderFront(nil) }
        other.orderOut(nil)
        let close = closeFrames(taken)
        report(wasKey && close.count >= 3 && close.hidden, "click outside close: 3+ frames, hidden",
               "was key \(wasKey), \(close.count) frames between, hidden \(close.hidden)")
        await closeQuietly()
    }

    /// C6: a key 50 ms after `toggle()` lands in the search.
    private func keyDuringOpen() async {
        let taken = await record(on: screenForNextOpen(), for: 0.4) {
            controller.toggle()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.press("a", keyCode: 0) }
        }
        noteFrames(of: taken, name: "key open")
        report(controller.state.search == "a", "key during open goes to search",
               "search \"\(controller.state.search)\"")
        await closeQuietly()
    }

    /// C5: the Shortcuts action opens with the same motion.
    private func shortcutsOpen() async {
        // The action runs as a task; the end state is read 0.3 s after it opened the shelf.
        var rest: (ok: Bool, detail: String)?
        let taken = await record(on: screenForNextOpen(), for: 1.5) {
            Task { @MainActor in
                _ = try? await OpenShelfIntent().perform()
                try? await Task.sleep(for: .seconds(0.3))
                rest = (isAtRestShown(), restState())
            }
        }
        let frames = openFrames(taken)
        report(frames.startsLow && frames.intermediate >= 5 && rest?.ok == true, "Shortcuts open: animates",
               frames.detail + "; 0.3 s after the open " + (rest?.detail ?? "the action did not finish"))
        noteFrames(of: taken, name: "Shortcuts open")
        await closeQuietly()
    }

    /// C13: `toggle()` 40 ms into a close.
    private func reopenDuringClose() async {
        _ = await record(on: screenForNextOpen()) { controller.toggle() }
        _ = await record(for: 0.4) {
            controller.toggle()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { self.controller.toggle() }
        }
        report(isAtRestShown(), "reopen during close ends shown", restState())
        let focused = searchIsFocused
        press("b", keyCode: 11)
        await wait(0.15)
        report(focused && controller.state.search == "b", "reopen during close focuses search",
               "field focused \(focused), search \"\(controller.state.search)\"")
        await closeQuietly()
    }

    /// C14: toggles 50 ms apart from hidden.
    private func quickToggles() async {
        for (count, label) in [(10, "10 quick toggles end hidden"), (11, "11 quick toggles end shown at rest")] {
            await closeQuietly()
            _ = await record(on: screenForNextOpen(), for: 0.05 * Double(count - 1) + 0.4) {
                for index in 0..<count {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 * Double(index)) { self.controller.toggle() }
                }
            }
            let visible = panel?.isVisible ?? false
            report(count % 2 == 0 ? !visible : isAtRestShown(), label, restState())
        }
        await closeQuietly()
    }

    /// C4: 20 consecutive opens per condition. Before each counted open, the condition is set
    /// up (by the previous open or right before it) and confirmed; the open counts only then.
    private func conditions() async {
        func openAndCheck(on screen: NSScreen?, name: String) async -> Bool {
            let target = screen ?? screenForNextOpen()
            let taken = await record(on: target) { controller.show(on: target) }
            noteFrames(of: taken, name: name)
            return opensAnimate(taken)
        }
        func run(_ label: String, during: () async -> Bool = { true }, before: () -> Bool = { true },
                 screen: (Int) -> NSScreen? = { _ in nil }) async {
            await closeQuietly()
            _ = await openAndCheck(on: screen(0), name: label)
            var ready = await during()
            _ = await record { controller.toggle() } // a gesture close, as a person would
            var passed = 0, prepared = 0
            var problems: [String] = []
            for index in 1...20 {
                ready = before() && ready
                let animates = await openAndCheck(on: screen(index), name: label)
                if !animates { problems.append("#\(index) \(lastOpenDetail)") }
                if ready { prepared += 1 }
                if ready && animates { passed += 1 }
                ready = await during()
                _ = await record { controller.toggle() }
            }
            report(passed == 20, "\(label): 20 of 20 animate",
                   "\(passed) of 20 animate, \(prepared) of 20 prepared; " + problems.prefix(3).joined(separator: "; "))
        }

        var created = 0
        await run("after new item", before: {
            created += 1
            return controller.createTextItem("Probe item \(created): a new clip since the last open") != nil
        })

        await run("after search", during: {
            press("e", keyCode: 14)
            press("r", keyCode: 15)
            await wait(0.15)
            return controller.state.search == "er"
        })

        await run("after scroll to end", during: {
            // Scroll the card row to its end; more cards load near the end, so repeat.
            var atEnd = false
            for _ in 0..<4 {
                guard let view = panel?.contentView,
                      let row = PanelController.horizontalScrollView(in: view, atWindowPoint: NSPoint(x: 400, y: 100))
                else { return false }
                PanelController.scroll(row, byVerticalDelta: -99_999_999)
                await wait(0.1)
                let maxX = (row.documentView?.frame.width ?? 0) - row.contentView.bounds.width
                atEnd = maxX > 0 && row.contentView.bounds.origin.x >= maxX - 1
            }
            return atEnd
        })

        // Two screens of different widths, alternating; with one screen, the panel is left
        // 300 pt narrower before each open.
        let screens = NSScreen.screens
        if let other = screens.dropFirst().first(where: { $0.frame.width != screens[0].frame.width }) {
            await run("other screen width", screen: { $0 % 2 == 0 ? screens[0] : other })
        } else {
            await run("other screen width", before: {
                guard let panel = self.panel else { return false }
                var narrower = panel.frame
                narrower.size.width -= 300
                panel.setFrame(narrower, display: false)
                return true
            }, screen: { _ in screens[0] })
        }
        await closeQuietly()
    }

    /// C16: with the source returning true, opens and closes only fade; switching it back slides again.
    private func reduceMotion() async {
        await closeQuietly()
        controller.reduceMotion = { true }
        let open = await record(on: screenForNextOpen()) { controller.toggle() }
        let close = await record { controller.toggle() }
        for (taken, label) in [(open, "reduce motion: open only fades"), (close, "reduce motion: close only fades")] {
            let visible = taken.filter { $0.isVisible && $0.isCommitted }
            let moved = visible.filter { abs($0.offset) > 0.01 }
            let fading = visible.filter { $0.opacity > 0.001 && $0.opacity < 0.999 }
            report(!visible.isEmpty && moved.isEmpty && fading.count >= 3, label,
                   "\(moved.count) frames off rest, \(fading.count) fading of \(visible.count)")
        }
        controller.reduceMotion = { false }
        let slide = await record(on: screenForNextOpen()) { controller.toggle() }
        let first = slide.first { $0.isVisible && $0.isCommitted }
        report((first?.offset ?? 0) >= 0.2 * height, "reduce motion read at each open",
               "first offset \(first.map { String(format: "%.1f", $0.offset) } ?? "none")")
        await closeQuietly()
    }

    /// C12: Settings and Welcome close the shelf in the same run-loop turn.
    private func instantCloses() async {
        let windows: [(String, () -> Void)] = [
            ("Settings closes shelf at once", { SettingsWindowController.shared.show() }),
            ("Welcome closes shelf at once", { WelcomeWindowController.shared.show() }),
        ]
        for (label, open) in windows {
            _ = await record(on: screenForNextOpen()) { controller.toggle() }
            let before = panel?.isVisible ?? false
            open()
            let hidden = !(panel?.isVisible ?? true) && !controller.isShown
            report(before && hidden, label, "visible before \(before), hidden in the same turn \(hidden)")
            // Take the window away without closing it, so nothing is remembered as seen.
            for window in NSApp.windows where window !== panel && window.isVisible && window.styleMask.contains(.titled) {
                window.orderOut(nil)
            }
            await wait(0.1)
        }
    }
}

/// Another window to take key focus, as a click outside the shelf does.
private final class ProbeKeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
#endif
