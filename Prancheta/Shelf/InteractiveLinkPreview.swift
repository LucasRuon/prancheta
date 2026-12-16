import SwiftUI
import WebKit
import Network

@Observable
final class InteractiveLinkPreview: NSObject, WKNavigationDelegate, WKUIDelegate {
    static let shared = InteractiveLinkPreview()
    static let timeout: Duration = .seconds(10)
    enum Phase: Equatable {
        case local, waiting, consent, loading, ready, failed(String)
    }

    private(set) var phase = Phase.local
    private(set) var page: WKWebView?
    private var work: Task<Void, Never>?
    private(set) var displayedHost: String?
    private var network: PreviewNetwork?
    private var deadline: Task<Void, Never>?
    private var selectedID: UUID?
    private let defaults: UserDefaults
    private let load: (WKWebView, URLRequest) -> Void
    private var appliedChoice: Bool?

    init(defaults: UserDefaults = .standard, load: @escaping (WKWebView, URLRequest) -> Void = { view, request in
        view.load(request)
    }) {
        self.defaults = defaults
        self.load = load
    }

    func choose(_ allowed: Bool, for item: ClipItem) {
        defaults.set(allowed, forKey: SettingsKey.interactiveLinkPreview)
        select(item, switching: false)
    }

    private var choice: Bool? {
        defaults.object(forKey: SettingsKey.interactiveLinkPreview) as? Bool
    }

    func preferencesChanged(for item: ClipItem) {
        guard selectedID == item.uuid else { return }
        if !defaults.bool(forKey: SettingsKey.linkPreviews) || choice != appliedChoice {
            select(item, switching: false)
        }
    }

    func eligible(_ item: ClipItem) -> URL? {
        guard defaults.bool(forKey: SettingsKey.linkPreviews), item.kind == .link, item.sensitiveKind == nil,
              let url = item.linkURL, LinkSafety.shouldFetchPreview(url),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        if parts.scheme?.lowercased() == "http" {
            if parts.port == 80 { parts.port = nil }
            parts.scheme = "https"
        }
        guard let secure = parts.url, Self.allows(secure) else { return nil }
        return secure
    }

    func select(_ item: ClipItem, switching: Bool) {
        stop()
        guard item.kind == .link else { return }
        selectedID = item.uuid
        appliedChoice = choice
        guard let url = eligible(item), choice != false else { return }
        phase = .waiting
        work = Task { [self] in
            if switching { try? await Task.sleep(for: .milliseconds(500)) }
            guard !Task.isCancelled, eligible(item) == url else { return }
            guard choice != nil else {
                phase = .consent
                return
            }
            guard choice == true else { phase = .local; return }
            phase = .loading
            deadline = Task { [weak self] in
                try? await Task.sleep(for: Self.timeout)
                if !Task.isCancelled { self?.timedOut() }
            }
            do {
                let filter = try PreviewNetwork()
                network = filter
                let proxy = try await filter.start()
                let rules = try await Self.rules()
                guard !Task.isCancelled else { return }
                guard eligible(item) == url, choice == true else { stop(); return }
                let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 720, height: 400),
                                     configuration: Self.configuration(rules, proxy: proxy))
                view.navigationDelegate = self
                view.uiDelegate = self
                page = view
                load(view, URLRequest(url: url, timeoutInterval: 10))
            } catch {
                if !Task.isCancelled { fail("Não foi possível preparar a prévia.") }
            }
        }
    }

    func timedOut() {
        if phase == .loading { fail("Tempo de espera esgotado.") }
    }

    func stop() {
        selectedID = nil
        finishSession()
        phase = .local
    }

    private func finishSession() {
        work?.cancel()
        work = nil
        deadline?.cancel()
        deadline = nil
        if let page {
            page.navigationDelegate = nil
            page.uiDelegate = nil
            page.stopLoading()
            page.setAllMediaPlaybackSuspended(true, completionHandler: nil)
        }
        network?.stop()
        network = nil
        page = nil
        displayedHost = nil
    }

    private func fail(_ reason: String) {
        finishSession()
        phase = .failed(reason)
    }

    static func configuration(_ rules: WKContentRuleList, proxy: ProxyConfiguration) -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.websiteDataStore.proxyConfigurations = [proxy]
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController.add(rules)
        return config
    }

    // Uma lista fixa: não persistir nomes de sites ou endereços do histórico nas regras.
    private static var compiledRules: WKContentRuleList?
    static func rules() async throws -> WKContentRuleList {
        if let compiledRules { return compiledRules }
        let filters = #"""
        [
          {"trigger":{"url-filter":".*"},"action":{"type":"block"}},
          {"trigger":{"url-filter":"^https://[a-z0-9.-]+\\.[a-z][a-z0-9-]*/"},"action":{"type":"ignore-previous-rules"}},
          {"trigger":{"url-filter":"^https://[a-z0-9.-]+\\.localhost/"},"action":{"type":"block"}},
          {"trigger":{"url-filter":"^https://[a-z0-9.-]+\\.local/"},"action":{"type":"block"}},
          {"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}},
          {"trigger":{"url-filter":"^blob:"},"action":{"type":"ignore-previous-rules"}}
        ]
        """#
        guard let rules = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "Prancheta-InteractivePreview", encodedContentRuleList: filters
        ) else { throw URLError(.cannotLoadFromNetwork) }
        compiledRules = rules
        return rules
    }

    static func allows(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && (url.port == nil || url.port == 443)
            && LinkSafety.shouldFetchPreview(url)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard page === webView, let frame = action.targetFrame else { return .cancel }
        if frame.isMainFrame && phase != .loading { return .cancel }
        guard let url = action.request.url, action.navigationType == .other,
              !action.shouldPerformDownload, Self.allows(url) else {
            if frame.isMainFrame { fail("Este destino não permite prévia.") }
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard page === webView else { return .cancel }
        guard let http = response.response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let url = http.url, Self.allows(url), response.canShowMIMEType,
              http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") != true
        else {
            if response.isForMainFrame { fail("O site não permite exibir este conteúdo.") }
            return .cancel
        }
        if response.isForMainFrame { displayedHost = url.host() }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard page === webView else { return }
        deadline?.cancel()
        phase = .ready
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if page === webView { fail("Não foi possível carregar a página.") }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if page === webView { fail("Não foi possível carregar a página.") }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if page === webView { fail("O processo da página foi encerrado.") }
    }

    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
            ? (.performDefaultHandling, nil) : (.cancelAuthenticationChallenge, nil)
    }

    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                 initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision { .deny }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo) async -> [URL]? { nil }
}

struct InteractiveLinkView: View {
    let item: ClipItem
    private let preview = InteractiveLinkPreview.shared
    @AppStorage(SettingsKey.linkPreviews) private var enabled = true
    @AppStorage(SettingsKey.interactiveLinkPreview) private var choice: Bool?

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(preview.displayedHost ?? item.linkURL?.host() ?? "").font(.headline)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                if preview.eligible(item) != nil, preview.phase != .consent, preview.phase != .waiting {
                    let local = choice != true
                    Button(local ? "Ativar prévia interativa" : "Só título e imagem") {
                        preview.choose(local, for: item)
                    }
                }
                Button("Abrir no Navegador") { PanelController.shared.openLink(item) }
                    .help(item.linkURL?.host() ?? "")
            }
            ZStack {
                if let page = preview.page {
                    WebContent(page: page).id(ObjectIdentifier(page))
                        .allowsHitTesting(preview.phase == .ready)
                }
                if preview.phase != .ready {
                    VStack(spacing: 8) {
                        if preview.phase != .consent, let data = item.linkImageData, let image = NSImage(data: data) {
                            Image(nsImage: image).resizable().scaledToFit().layoutPriority(-1)
                        }
                        if let title = item.linkTitle {
                            Text(title).font(.headline).lineLimit(2)
                        }
                        Text(item.text).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
                        switch preview.phase {
                        case .consent:
                            Text("Ao abrir a prévia ou parar 0,5 s em outro link, o site e terceiros podem receber uma visita.")
                                .multilineTextAlignment(.center).frame(maxWidth: 420)
                            HStack {
                                Button("Só título e imagem") { preview.choose(false, for: item) }
                                Button("Ativar prévia interativa") { preview.choose(true, for: item) }
                                    .buttonStyle(.borderedProminent)
                            }
                        case .failed(let reason): Text(reason)
                        case .loading: ProgressView().controlSize(.small)
                        default: EmptyView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(12)
        .onChange(of: enabled) { preview.preferencesChanged(for: item) }
        .onChange(of: choice) { preview.preferencesChanged(for: item) }
    }
}

private struct WebContent: NSViewRepresentable {
    let page: WKWebView
    func makeNSView(context: Context) -> WKWebView { page }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
