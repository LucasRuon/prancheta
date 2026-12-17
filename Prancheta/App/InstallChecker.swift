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
            alert.messageText = String(localized: "Prancheta is running from inside the .dmg")
            alert.informativeText = String(localized: "Quit, drag Prancheta to the Applications folder (choose Replace if one is already there) and open it from there. That way the app keeps working after you eject the disk.")
            alert.addButton(withTitle: String(localized: "Show Applications"))
            alert.addButton(withTitle: String(localized: "Keep Running"))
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

        let list = copies.map { String(localized: "• \($0.url.lastPathComponent) (version \($0.version)), in \($0.url.deletingLastPathComponent().path)") }
            .joined(separator: "\n")
        let alert = NSAlert()
        alert.messageText = copies.count == 1 ? String(localized: "There is another copy of Prancheta on this Mac")
                                              : String(localized: "There are \(copies.count) other copies of Prancheta on this Mac")
        alert.informativeText = list + "\n\n" + String(localized: "Two copies open at the same time compete for the clipboard and the shortcut. Quit and delete the one you don't want to use; the history and settings are the same in both.")
        alert.addButton(withTitle: String(localized: "Show in Finder"))
        alert.addButton(withTitle: String(localized: "Not Now"))
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: "Don't warn me again")
        NSApp.activate()
        let response = alert.runModal()
        if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: suppressKey) }
        if response == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting(copies.map(\.url))
        }
    }
}
