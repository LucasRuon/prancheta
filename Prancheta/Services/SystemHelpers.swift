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
            NSLog("Prancheta: could not change the login item: \(error)")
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

/// Quits and opens this same copy of the app again, for a new language to take effect.
enum AppRelauncher {
    static func relaunch() {
        // A short shell waits for this process to exit before reopening, so the two
        // copies never run together (clipboard monitor, global shortcut).
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"",
            "relaunch", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundleURL.path,
        ]
        do {
            try process.run()
        } catch {
            NSLog("Prancheta: could not schedule the relaunch: \(error)")
            return
        }
        NSApp.terminate(nil)
    }
}
