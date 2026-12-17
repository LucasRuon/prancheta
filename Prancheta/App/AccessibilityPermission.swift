import AppKit
import ApplicationServices

/// Pedido da permissão de Acessibilidade, que a Prancheta usa para colar direto no app
/// da frente (simula o ⌘V).
///
/// O macOS amarra a permissão à identidade do app. Com assinatura ad-hoc isso é o hash do
/// binário, que muda a cada versão: depois de atualizar, a chave em Ajustes continua
/// ligada, mas não vale para o app novo e ele pede de novo. Aqui o app reconhece esse
/// caso, explica e limpa a entrada antiga para o macOS pedir do zero.
@MainActor
enum AccessibilityPermission {
    private static let grantedKey = "accessibilityWasGranted"
    private static let promptedKey = "accessibilityPrompted"
    private static var askedThisLaunch = false

    /// Guarda que a permissão já funcionou neste Mac (para reconhecer o caso acima depois).
    static func rememberGranted() {
        if !UserDefaults.standard.bool(forKey: grantedKey) {
            UserDefaults.standard.set(true, forKey: grantedKey)
        }
    }

    /// - Parameter automatic: `true` quando o pedido vem de uma tentativa de colar, não de
    ///   um botão. Aí o aviso aparece uma vez por abertura do app, para não interromper
    ///   cada colada.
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

    /// Apaga a linha antiga da Prancheta na lista de Acessibilidade (não precisa de senha).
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
