import AppKit
import Observation

/// Notify when a new Prancheta version is available.
///
/// Query the latest release published on GitHub (public API, no login) and
/// compare it with the installed version. Download and install nothing: the alert leads
/// to the release page, where the user downloads the `.dmg`.
/// Only the page request goes over the network; no history leaves the Mac.
@MainActor @Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    struct Release {
        let version: AppVersion
        let page: URL
    }

    /// A release newer than the installed one, if available.
    private(set) var available: Release?
    private(set) var isChecking = false

    private static let endpoint = URL(string: "https://api.github.com/repos/LucasRuon/prancheta/releases/latest")!
    private static let lastCheckKey = "lastUpdateCheck"
    private static let interval: TimeInterval = 24 * 60 * 60

    private var timer: Timer?

    static var installedVersion: AppVersion? {
        AppVersion(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    }

    /// Called at app launch: check now (if a day has elapsed) and
    /// periodically, since Prancheta often stays open for days.
    func start() {
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
    }

    private func checkIfDue() {
        guard AppSettings.checkForUpdates else { return }
        let last = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) >= Self.interval else { return }
        Task { _ = await check() }
    }

    /// Query GitHub. Return `nil` on failure (offline, API limit…).
    @discardableResult
    func check() async -> Result<Release?, Error> {
        isChecking = true
        defer { isChecking = false }

        var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Prancheta", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String, let version = AppVersion(tag),
                  let link = (json["html_url"] as? String).flatMap(URL.init(string:)),
                  link.scheme == "https", link.host() == "github.com",
                  link.path().hasPrefix("/LucasRuon/prancheta/")
            else { throw URLError(.badServerResponse) }

            UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
            if let installed = Self.installedVersion, version > installed {
                let release = Release(version: version, page: link)
                available = release
                return .success(release)
            }
            available = nil
            return .success(nil)
        } catch {
            return .failure(error)
        }
    }

    /// "Check for Updates…" menu item: check immediately and respond with an alert.
    func checkAndReport() {
        Task {
            let result = await check()
            let alert = NSAlert()
            switch result {
            case .success(let release?):
                alert.messageText = String(localized: "Version \(release.version.description) is available")
                alert.informativeText = String(localized: "You have version \(Self.installedVersion?.description ?? "?"). Download the new .dmg from the release page and drag Prancheta to Applications, choosing Replace. Your history stays.")
                alert.addButton(withTitle: String(localized: "Open Release Page"))
                alert.addButton(withTitle: String(localized: "Not Now"))
                NSApp.activate()
                if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(release.page) }
            case .success(nil):
                alert.messageText = String(localized: "Prancheta is up to date")
                alert.informativeText = String(localized: "You have version \(Self.installedVersion?.description ?? "?"), the latest.")
                NSApp.activate()
                alert.runModal()
            case .failure:
                alert.messageText = String(localized: "Couldn't check for updates")
                alert.informativeText = String(localized: "Check your internet connection and try again.")
                NSApp.activate()
                alert.runModal()
            }
        }
    }
}
