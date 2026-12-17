import SwiftUI
import WebKit
import Network

@Observable
final class InteractiveLinkPreview: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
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
    private let makePage: @MainActor (CGRect, WKWebViewConfiguration) -> WKWebView
    private var directVideo = false
    private var appliedChoice: Bool?

    init(defaults: UserDefaults = .standard,
         makePage: @escaping @MainActor (CGRect, WKWebViewConfiguration) -> WKWebView = WKWebView.init(frame:configuration:)) {
        self.defaults = defaults
        self.makePage = makePage
    }

    func choose(_ allowed: Bool, for item: ClipItem) {
        defaults.set(allowed, forKey: SettingsKey.interactiveLinkPreview)
        select(item, switching: false)
    }

    private var choice: Bool? {
        defaults.bool(forKey: SettingsKey.linkPreviews)
            ? defaults.object(forKey: SettingsKey.interactiveLinkPreview) as? Bool : false
    }

    func preferencesChanged(for item: ClipItem) {
        guard selectedID == item.uuid, appliedChoice != choice else { return }
        select(item, switching: false)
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
                let view = makePage(CGRect(x: 0, y: 0, width: 720, height: 400),
                                    Self.configuration(rules, proxy: proxy))
                view.navigationDelegate = self
                view.uiDelegate = self
                page = view
                if url.pathExtension.lowercased() == "mp4" {
                    directVideo = true
                    displayedHost = url.host()
                    view.configuration.userContentController.add(self, name: "videoError")
                    view.loadHTMLString(Self.videoDocument(url), baseURL: nil)
                } else {
                    view.load(URLRequest(url: url, timeoutInterval: 10))
                }
            } catch {
                if !Task.isCancelled { fail(String(localized: "Couldn't prepare the preview.")) }
            }
        }
    }

    // O MP4 é um recurso do player, não o documento principal. O WebKit
    // mantém a mesma sessão filtrada e pede os trechos conforme a reprodução.
    static func videoDocument(_ url: URL) -> String {
        let source = url.absoluteString
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let label = String(localized: "Video preview").replacingOccurrences(of: "\"", with: "&quot;")
        return """
        <!doctype html><html lang="\(AppLanguage.current.rawValue)"><head>
        <meta name="referrer" content="no-referrer">
        <style>body{margin:0;background:black}video{display:block;width:100%;height:100vh;object-fit:contain}</style>
        </head><body>
        <video controls playsinline preload="metadata" aria-label="\(label)"
               onerror="window.webkit.messageHandlers.videoError.postMessage('error')" src="\(source)"></video>
        </body></html>
        """
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard directVideo, let page, message.webView === page, message.frameInfo.isMainFrame,
              message.name == "videoError" else { return }
        fail(String(localized: "Couldn't play the video."))
    }

    private func timedOut() {
        if phase == .loading { fail(String(localized: "Timed out.")) }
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
            if directVideo {
                page.configuration.userContentController.removeScriptMessageHandler(forName: "videoError")
            }
            page.navigationDelegate = nil
            page.uiDelegate = nil
            page.stopLoading()
            page.setAllMediaPlaybackSuspended(true, completionHandler: nil)
        }
        directVideo = false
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
        config.allowsAirPlayForMediaPlayback = false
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
        return navigationPolicy(action.request, main: frame.isMainFrame, type: action.navigationType,
                                download: action.shouldPerformDownload)
    }

    func navigationPolicy(_ request: URLRequest, main: Bool, type: WKNavigationType, download: Bool) -> WKNavigationActionPolicy {
        if main && phase != .loading { return .cancel }
        if directVideo {
            return main && type == .other && !download && request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
        guard let url = request.url, type == .other, request.httpMethod == "GET",
              !download, Self.allows(url) else {
            if main { fail(String(localized: "This destination doesn't allow a preview.")) }
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard page === webView else { return .cancel }
        return responsePolicy(response.response, main: response.isForMainFrame, canShow: response.canShowMIMEType)
    }

    func responsePolicy(_ response: URLResponse, main: Bool, canShow: Bool) -> WKNavigationResponsePolicy {
        if directVideo {
            return main && phase == .loading && response.url?.absoluteString == "about:blank"
                && response.mimeType == "text/html" && canShow ? .allow : .cancel
        }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let url = http.url, Self.allows(url), canShow,
              http.value(forHTTPHeaderField: "Content-Disposition")?.trimmingCharacters(in: .whitespaces)
                .lowercased().hasPrefix("attachment") != true
        else {
            if main { fail(String(localized: "The site doesn't allow showing this content.")) }
            return .cancel
        }
        if main { displayedHost = url.host() }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard page === webView else { return }
        deadline?.cancel()
        phase = .ready
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if page === webView { fail(String(localized: "Couldn't load the page.")) }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if page === webView { fail(String(localized: "Couldn't load the page.")) }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if page === webView { fail(String(localized: "The page's process ended.")) }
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
    let preview: InteractiveLinkPreview
    @AppStorage(SettingsKey.linkPreviews) private var enabled = true
    @AppStorage(SettingsKey.interactiveLinkPreview) private var choice: Bool?

    enum Consent: String, CaseIterable {
        case local, interactive

        var title: String {
            switch self {
            case .local: String(localized: "Title and Image Only")
            case .interactive: String(localized: "Turn On Interactive Preview")
            }
        }
    }

    func choose(_ option: Consent) {
        preview.choose(option == .interactive, for: item)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(preview.displayedHost ?? item.linkURL?.host() ?? "").font(.headline)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                if preview.eligible(item) != nil, preview.phase != .consent, preview.phase != .waiting {
                    let local = choice != true
                    let option: Consent = local ? .interactive : .local
                    Button(option.title) { choose(option) }
                }
                Button("Open in Browser") { PanelController.shared.openLink(item) }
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
                            Text("When you open the preview or rest 0.5 s on another link, the site and third parties may get a visit.")
                                .multilineTextAlignment(.center).frame(maxWidth: 420)
                            HStack {
                                Button(Consent.local.title) { choose(.local) }
                                Button(Consent.interactive.title) { choose(.interactive) }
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
