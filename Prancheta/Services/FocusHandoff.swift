import ApplicationServices

/// Decides when ⌘V can be sent after the shelf hides.
///
/// The shelf is a non-activating panel: the app underneath stays frontmost, but
/// keyboard focus belongs to Prancheta while the shelf is open. The system-wide
/// Accessibility focus reports which process has it. Once that is no longer
/// Prancheta, the keystroke reaches the app underneath. This replaces a fixed
/// 80 ms wait, which could be too short on a busy Mac and is usually too long.
enum FocusHandoff {
    /// Upper limit when Accessibility does not answer (an app that is not responding, for example).
    nonisolated static let timeout: Duration = .milliseconds(200)
    nonisolated static let pollInterval: Duration = .milliseconds(5)

    enum Decision: Equatable { case send, wait, cancel }

    /// - Parameters:
    ///   - focusedPID: process with keyboard focus, or `nil` when Accessibility did not answer.
    ///   - targetPID: the app ⌘V is meant for (frontmost when the shelf hid), or `nil` if unknown.
    ///   - frontmostPID: the frontmost app now, used when Accessibility never answers.
    ///   - clipboardUnchanged: `false` when something else was copied during the wait.
    /// - Returns: `cancel` when the destination or the clipboard changed meanwhile:
    ///   the item stays copied instead of being pasted into the wrong place.
    nonisolated static func decide(focusedPID: pid_t?, ownPID: pid_t, targetPID: pid_t?,
                                   frontmostPID: pid_t?, clipboardUnchanged: Bool,
                                   elapsed: Duration) -> Decision {
        guard clipboardUnchanged else { return .cancel }
        if let focusedPID {
            if focusedPID == targetPID || (targetPID == nil && focusedPID != ownPID) {
                // The frontmost app is read after the focus query: both must still agree.
                return frontmostPID == nil || frontmostPID == focusedPID ? .send : .cancel
            }
            if focusedPID != ownPID { return .cancel }
        }
        guard elapsed >= timeout else { return .wait }
        // Focus is still with Prancheta (the shelf reopened, for example): never paste into it.
        if focusedPID != nil { return .cancel }
        // Accessibility never answered: fall back to the frontmost app. A known destination
        // must still be in front (Prancheta itself counts when it was the destination);
        // an unknown one must at least not be Prancheta.
        guard let frontmostPID else { return .cancel }
        if let targetPID { return frontmostPID == targetPID ? .send : .cancel }
        return frontmostPID != ownPID ? .send : .cancel
    }

    /// Process that has keyboard focus, according to Accessibility.
    nonisolated static func focusedProcess() -> pid_t? {
        let system = AXUIElementCreateSystemWide()
        // Never block the main thread on an app that is not responding. On the
        // system-wide element this timeout is process-wide: restore the default after.
        AXUIElementSetMessagingTimeout(system, 0.05)
        defer { AXUIElementSetMessagingTimeout(system, 0) }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(value as! AXUIElement, &pid) == .success else { return nil }
        return pid
    }
}
