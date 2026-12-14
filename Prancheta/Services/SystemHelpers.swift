import AppKit
import ServiceManagement

/// "Abrir no Login": registra o app nos Itens de Início do macOS.
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Prancheta: não foi possível mudar o item de início: \(error)")
        }
        // Se o macOS pedir aprovação, abre o lugar certo nos Ajustes.
        if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}

/// Som curto ao copiar e colar (Configurações → Geral → Efeitos Sonoros).
enum SoundEffects {
    static func play() {
        guard AppSettings.soundEffects, let sound = NSSound(named: "Pop") else { return }
        sound.volume = 0.3
        sound.stop()
        sound.play()
    }
}

/// Nome e ícone de um app a partir do bundle ID.
enum AppInfo {
    static func name(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "")
    }
}
