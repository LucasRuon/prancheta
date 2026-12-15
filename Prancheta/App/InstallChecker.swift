import AppKit

/// Avisa, uma vez ao abrir, se a instalação tem um problema comum:
/// duas cópias da Prancheta ou o app rodando de dentro do `.dmg`.
@MainActor
enum InstallChecker {
    private static let suppressKey = "suppressDuplicateCopyWarning"

    static func runAfterLaunch() {
        // Espera a barra e a tela de boas-vindas terminarem de subir.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { check() }
    }

    private static func check() {
        let appURL = Bundle.main.bundleURL

        if InstallCheck.isRunningFromDiskImage(appURL) {
            let alert = NSAlert()
            alert.messageText = "A Prancheta está rodando de dentro do .dmg"
            alert.informativeText = "Feche, arraste a Prancheta para a pasta Aplicativos (escolha Substituir se já houver uma) e abra de lá. Assim o app continua funcionando quando você ejetar o disco."
            alert.addButton(withTitle: "Mostrar Aplicativos")
            alert.addButton(withTitle: "Continuar Assim")
            NSApp.activate()
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications"))
            }
            return
        }

        guard !UserDefaults.standard.bool(forKey: suppressKey),
              let bundleID = Bundle.main.bundleIdentifier else { return }
        let folders = [URL(fileURLWithPath: "/Applications"), URL.applicationDirectory,
                       URL.homeDirectory.appending(path: "Applications", directoryHint: .isDirectory),
                       URL.downloadsDirectory, URL.desktopDirectory]
        let copies = InstallCheck.otherCopies(bundleID: bundleID, current: appURL, in: folders)
        guard !copies.isEmpty else { return }

        let list = copies.map { "• \($0.url.lastPathComponent) (versão \($0.version)), em \($0.url.deletingLastPathComponent().path)" }
            .joined(separator: "\n")
        let alert = NSAlert()
        alert.messageText = copies.count == 1 ? "Há outra cópia da Prancheta neste Mac"
                                              : "Há \(copies.count) outras cópias da Prancheta neste Mac"
        alert.informativeText = "\(list)\n\nDuas cópias abertas ao mesmo tempo disputam a área de transferência e o atalho. Feche e apague a que você não quer usar; o histórico e as configurações são os mesmos nas duas."
        alert.addButton(withTitle: "Mostrar no Finder")
        alert.addButton(withTitle: "Agora Não")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Não avisar de novo"
        NSApp.activate()
        let response = alert.runModal()
        if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: suppressKey) }
        if response == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting(copies.map(\.url))
        }
    }
}
