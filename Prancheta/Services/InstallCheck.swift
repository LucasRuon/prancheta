import Foundation

/// Check how Prancheta was installed: whether another copy exists on the Mac
/// (happens when choosing "Keep Both" while dragging to Applications) and whether
/// it is running from inside the `.dmg`. Pure logic, so it can be tested.
nonisolated enum InstallCheck {
    struct Copy: Equatable {
        let url: URL
        let version: String
    }

    /// Other app copies (same identifier) in the given folders, without looking
    /// inside subfolders. The running copy does not count.
    static func otherCopies(bundleID: String, current: URL, in folders: [URL]) -> [Copy] {
        let me = current.resolvingSymlinksInPath().standardizedFileURL
        var found: [Copy] = []
        var seen: Set<URL> = []
        for folder in folders {
            let apps = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for app in apps where app.pathExtension == "app" {
                // The name filters quickly; the identifier confirms.
                guard app.lastPathComponent.localizedCaseInsensitiveContains("prancheta"),
                      app.resolvingSymlinksInPath().standardizedFileURL != me,
                      let bundle = Bundle(url: app), bundle.bundleIdentifier == bundleID
                else { continue }
                // The same folder may appear twice in the list (e.g. /Applications).
                guard seen.insert(app.resolvingSymlinksInPath().standardizedFileURL).inserted else { continue }
                let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                found.append(Copy(url: app, version: version))
            }
        }
        return found.sorted { $0.url.path < $1.url.path }
    }

    /// The app is on a mounted disk (`/Volumes/...`), as when opened
    /// directly from the `.dmg` without dragging to Applications.
    static func isRunningFromDiskImage(_ appURL: URL) -> Bool {
        appURL.resolvingSymlinksInPath().path.hasPrefix("/Volumes/")
    }
}
