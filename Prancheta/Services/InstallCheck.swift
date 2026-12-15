import Foundation

/// Confere como a Prancheta foi instalada: se há outra cópia dela no Mac
/// (acontece ao escolher "Manter ambos" ao arrastar para Aplicativos) e se
/// está rodando de dentro do `.dmg`. Só lógica, para poder ser testada.
nonisolated enum InstallCheck {
    struct Copy: Equatable {
        let url: URL
        let version: String
    }

    /// Outras cópias do app (mesmo identificador) nas pastas dadas, sem olhar
    /// dentro de subpastas. A cópia que está rodando não conta.
    static func otherCopies(bundleID: String, current: URL, in folders: [URL]) -> [Copy] {
        let me = current.resolvingSymlinksInPath().standardizedFileURL
        var found: [Copy] = []
        var seen: Set<URL> = []
        for folder in folders {
            let apps = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for app in apps where app.pathExtension == "app" {
                // O nome filtra rápido; o identificador confirma.
                guard app.lastPathComponent.localizedCaseInsensitiveContains("prancheta"),
                      app.resolvingSymlinksInPath().standardizedFileURL != me,
                      let bundle = Bundle(url: app), bundle.bundleIdentifier == bundleID
                else { continue }
                // A mesma pasta pode vir duas vezes na lista (ex.: /Applications).
                guard seen.insert(app.resolvingSymlinksInPath().standardizedFileURL).inserted else { continue }
                let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                found.append(Copy(url: app, version: version))
            }
        }
        return found.sorted { $0.url.path < $1.url.path }
    }

    /// O app está num disco montado (`/Volumes/...`), como quando se abre
    /// direto do `.dmg` sem arrastar para Aplicativos.
    static func isRunningFromDiskImage(_ appURL: URL) -> Bool {
        appURL.resolvingSymlinksInPath().path.hasPrefix("/Volumes/")
    }
}
