import Foundation

func runInstallCheckTests() {
    section("Instalação")

    let root = FileManager.default.temporaryDirectory.appending(path: "prancheta-install-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func makeApp(_ name: String, id: String, version: String, in folder: URL) -> URL {
        let app = folder.appending(path: name)
        let contents = app.appending(path: "Contents")
        try? FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version,
                                    "CFBundleName": name]
        (plist as NSDictionary).write(to: contents.appending(path: "Info.plist"), atomically: true)
        return app
    }

    let apps = root.appending(path: "Applications")
    let downloads = root.appending(path: "Downloads")
    let id = "com.lucasruon.Prancheta"
    let current = makeApp("Prancheta.app", id: id, version: "1.3", in: apps)
    makeApp("Prancheta 2.app", id: id, version: "1.2.1", in: apps)
    makeApp("Prancheta.app", id: id, version: "1.1", in: downloads)
    makeApp("Prancheta Outra.app", id: "com.outro.App", version: "9", in: apps)   // mesmo nome, outro app
    makeApp("Safari.app", id: id, version: "1", in: apps)                        // nome sem "prancheta"

    let found = InstallCheck.otherCopies(bundleID: id, current: current, in: [apps, downloads])
    expect(found.map { $0.url.lastPathComponent }, ["Prancheta 2.app", "Prancheta.app"], "acha as duas cópias (Downloads e Aplicativos)")
    expect(found.map(\.version).sorted(), ["1.1", "1.2.1"], "lê a versão de cada uma")
    expect(found.contains { $0.url == current }, false, "não conta o app que está rodando")
    expect(InstallCheck.otherCopies(bundleID: id, current: current, in: [apps, apps, downloads]).count, 2, "pasta repetida na lista não duplica")
    expect(InstallCheck.otherCopies(bundleID: id, current: current, in: [root.appending(path: "nao-existe")]).count, 0, "pasta inexistente")

    let alone = root.appending(path: "Sozinho")
    let only = makeApp("Prancheta.app", id: id, version: "1.3", in: alone)
    expect(InstallCheck.otherCopies(bundleID: id, current: only, in: [alone]).count, 0, "uma cópia só: sem aviso")

    expect(InstallCheck.isRunningFromDiskImage(URL(fileURLWithPath: "/Volumes/Prancheta/Prancheta.app")), true, "rodando do .dmg")
    expect(InstallCheck.isRunningFromDiskImage(URL(fileURLWithPath: "/Applications/Prancheta.app")), false, "em Aplicativos")
}
