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
        alert.messageText = "Falta liberar a Acessibilidade para esta versão"
        alert.informativeText = "Para colar direto, a Prancheta precisa da permissão de Acessibilidade. Se ela já aparece ligada em Ajustes, a permissão é de uma versão anterior do app e o macOS não a aplica a esta.\n\n“Corrigir e Permitir” limpa a entrada antiga e pede a permissão de novo."
        alert.addButton(withTitle: "Corrigir e Permitir")
        alert.addButton(withTitle: "Abrir Ajustes")
        alert.addButton(withTitle: "Agora Não")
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
