import Foundation

func runInstallCheckTests() {
    section("Installation")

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
    makeApp("Prancheta Outra.app", id: "com.outro.App", version: "9", in: apps)   // same name, different app
    makeApp("Safari.app", id: id, version: "1", in: apps)                        // name without "prancheta"

    let found = InstallCheck.otherCopies(bundleID: id, current: current, in: [apps, downloads])
    expect(found.map { $0.url.lastPathComponent }, ["Prancheta 2.app", "Prancheta.app"], "finds both copies (Downloads and Applications)")
    expect(found.map(\.version).sorted(), ["1.1", "1.2.1"], "reads each copy's version")
    expect(found.contains { $0.url == current }, false, "excludes the running app")
    expect(InstallCheck.otherCopies(bundleID: id, current: current, in: [apps, apps, downloads]).count, 2, "repeated folder in list creates no duplicates")
    expect(InstallCheck.otherCopies(bundleID: id, current: current, in: [root.appending(path: "nao-existe")]).count, 0, "missing folder")

    let alone = root.appending(path: "Sozinho")
    let only = makeApp("Prancheta.app", id: id, version: "1.3", in: alone)
    expect(InstallCheck.otherCopies(bundleID: id, current: only, in: [alone]).count, 0, "only one copy: no warning")

    expect(InstallCheck.isRunningFromDiskImage(URL(fileURLWithPath: "/Volumes/Prancheta/Prancheta.app")), true, "running from the .dmg")
    expect(InstallCheck.isRunningFromDiskImage(URL(fileURLWithPath: "/Applications/Prancheta.app")), false, "in Applications")
}
