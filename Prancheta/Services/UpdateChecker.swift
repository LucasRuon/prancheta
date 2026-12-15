import AppKit
import Observation

/// Avisa quando existe uma versão nova da Prancheta.
///
/// Consulta a última release publicada no GitHub (API pública, sem login) e
/// compara com a versão instalada. Não baixa nem instala nada: o aviso leva
/// para a página da release, de onde a pessoa baixa o `.dmg`.
/// Só o que vai pela rede é o pedido da página; nada do histórico sai do Mac.
@MainActor @Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    struct Release {
        let version: AppVersion
        let page: URL
    }

    /// Release mais nova que a instalada, se houver.
    private(set) var available: Release?
    private(set) var isChecking = false

    private static let endpoint = URL(string: "https://api.github.com/repos/LucasRuon/prancheta/releases/latest")!
    private static let lastCheckKey = "lastUpdateCheck"
    private static let interval: TimeInterval = 24 * 60 * 60

    private var timer: Timer?

    static var installedVersion: AppVersion? {
        AppVersion(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    }

    /// Chamado na abertura do app: confere agora (se já passou um dia) e de
    /// tempos em tempos, porque a Prancheta costuma ficar aberta por dias.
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

    /// Consulta o GitHub. Devolve `nil` se não conseguiu (sem internet, limite da API…).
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

    /// "Verificar Atualizações…" do menu: confere na hora e responde com um alerta.
    func checkAndReport() {
        Task {
            let result = await check()
            let alert = NSAlert()
            switch result {
            case .success(let release?):
                alert.messageText = "A versão \(release.version) está disponível"
                alert.informativeText = "Você está na \(Self.installedVersion?.description ?? "?"). Baixe o novo .dmg na página da versão e arraste a Prancheta para Aplicativos, escolhendo Substituir. Seu histórico continua."
                alert.addButton(withTitle: "Abrir Página da Versão")
                alert.addButton(withTitle: "Agora Não")
                NSApp.activate()
                if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(release.page) }
            case .success(nil):
                alert.messageText = "A Prancheta está atualizada"
                alert.informativeText = "Você está na versão \(Self.installedVersion?.description ?? "?"), a mais recente."
                NSApp.activate()
                alert.runModal()
            case .failure:
                alert.messageText = "Não foi possível verificar"
                alert.informativeText = "Confira a conexão com a internet e tente de novo."
                NSApp.activate()
                alert.runModal()
            }
        }
    }
}
