import AppKit
import ApplicationServices

/// Requests Accessibility permission, which Prancheta uses to paste directly into the
/// frontmost app (by simulating ⌘V).
///
/// macOS ties permission to the app's identity. With ad-hoc signing, that is the binary
/// hash, which changes with each version: after an update, the switch in Settings stays
/// on, but does not apply to the new app, so it asks again. Here the app detects that
/// case, explains it and clears the old entry so macOS can ask from scratch.
@MainActor
enum AccessibilityPermission {
    private static let grantedKey = "accessibilityWasGranted"
    private static let promptedKey = "accessibilityPrompted"
    private static var askedThisLaunch = false

    /// Remembers that permission worked on this Mac (to detect the case above later).
    static func rememberGranted() {
        if !UserDefaults.standard.bool(forKey: grantedKey) {
            UserDefaults.standard.set(true, forKey: grantedKey)
        }
    }

    /// - Parameter automatic: `true` when the request comes from a paste attempt rather than
    ///   a button. The alert then appears once per launch, so it does not interrupt
    ///   every paste.
    static func request(automatic: Bool) {
        if automatic {
            guard !askedThisLaunch else { return }
            askedThisLaunch = true
        }
        let defaults = UserDefaults.standard
        let stale = AccessibilityState.isStale(
            trusted: AXIsProcessTrusted(),
            wasGranted: defaults.bool(forKey: grantedKey),
            askedBefore: defaults.bool(forKey: promptedKey) || defaults.bool(forKey: "welcomeShown"))
        if stale {
            explainAndRepair()
        } else {
            prompt()
        }
    }

    private static func prompt() {
        UserDefaults.standard.set(true, forKey: promptedKey)
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private static func explainAndRepair() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Accessibility still needs to be allowed for this version")
        alert.informativeText = String(localized: "To paste directly, Prancheta needs the Accessibility permission. If it already shows as on in System Settings, the permission belongs to an earlier version of the app and macOS doesn't apply it to this one.\n\n“Fix and Allow” clears the old entry and asks for the permission again.")
        alert.addButton(withTitle: String(localized: "Fix and Allow"))
        alert.addButton(withTitle: String(localized: "Open System Settings"))
        alert.addButton(withTitle: String(localized: "Not Now"))
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            resetEntry()
            prompt()
        case .alertSecondButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }

    /// Removes Prancheta's old entry from the Accessibility list (no password required).
    private static func resetEntry() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "Accessibility", bundleID]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
        UserDefaults.standard.set(false, forKey: grantedKey)
    }
}
