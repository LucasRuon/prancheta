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

    /// - Parameter focusedPID: process with keyboard focus, or `nil` when Accessibility did not answer.
    nonisolated static func canSend(focusedPID: pid_t?, ownPID: pid_t, elapsed: Duration) -> Bool {
        if let focusedPID, focusedPID != ownPID { return true }
        return elapsed >= timeout
    }

    /// Process that has keyboard focus, according to Accessibility.
    nonisolated static func focusedProcess() -> pid_t? {
        let system = AXUIElementCreateSystemWide()
        // Never block the main thread on an app that is not responding.
        AXUIElementSetMessagingTimeout(system, 0.05)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(value as! AXUIElement, &pid) == .success else { return nil }
        return pid
    }
}
