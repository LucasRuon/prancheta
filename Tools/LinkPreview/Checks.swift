import AppKit
import Network
import os
import SwiftData
import WebKit

private final class TestPage: WKWebView {
    var stopped = false
    var suspended = false
    var onLoad: ((URLRequest) -> Void)?
    var document: String?

    override func load(_ request: URLRequest) -> WKNavigation? {
        onLoad?(request)
        return nil
    }

    override func loadHTMLString(_ string: String, baseURL: URL?) -> WKNavigation? {
        precondition(baseURL == nil)
        document = string
        return nil
    }

    override func stopLoading() {
        stopped = true
        super.stopLoading()
    }

    override func setAllMediaPlaybackSuspended(_ suspend: Bool,
                                              completionHandler: (@MainActor @Sendable () -> Void)? = nil) {
        suspended = suspend
        super.setAllMediaPlaybackSuspended(suspend, completionHandler: completionHandler)
    }
}

func checkPrototype() async {
    Task {
        try? await Task.sleep(for: .seconds(35))
        print("Prototype checks timed out.")
        exit(1)
    }
    let suite = "PranchetaTeste.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.register(defaults: [SettingsKey.linkPreviews: true])
    var requests: [URLRequest] = []
    var loadTimes: [ContinuousClock.Instant] = []
    let lab = InteractiveLinkPreview(defaults: defaults) { frame, configuration in
        let view = TestPage(frame: frame, configuration: configuration)
        view.onLoad = { request in
            loadTimes.append(.now)
            requests.append(request)
        }
        let config = view.configuration
        precondition(!config.websiteDataStore.isPersistent)
        precondition(config.websiteDataStore.proxyConfigurations.count == 1)
        precondition(!config.websiteDataStore.proxyConfigurations[0].allowFailover)
        precondition(config.mediaTypesRequiringUserActionForPlayback == .all)
        precondition(!config.allowsAirPlayForMediaPlayback && !config.preferences.javaScriptCanOpenWindowsAutomatically)
        return view
    }
    func loadPage(_ item: ClipItem) async -> TestPage {
        lab.select(item, switching: false)
        while lab.page == nil { try? await Task.sleep(for: .milliseconds(10)) }
        return lab.page as! TestPage
    }
    let panel = PreviewPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    precondition(!panel.canBecomeKey && !panel.canBecomeMain)
    let items: [ClipItem]
    do {
        // Before the shelf: a card's onAppear would trigger the real provider.
        try await checkMetadata()
        try Prototype.prepareShelf()
        let query = FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        items = try Persistence.container.mainContext.fetch(query)
    } catch { print(error); exit(1) }
    precondition(items.map(\.linkURL) == Sample.all.map(\.url))
    let first = items[0]
    let second = items[1]
    let controller = PanelController.shared
    precondition(controller.panelForBenchmark?.contentView != nil)
    controller.state.visibleIDs = items.map(\.persistentModelID)
    func key(_ code: UInt16) -> Bool {
        controller.handleKey(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                             windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                                             isARepeat: false, keyCode: code)!)
    }
    controller.state.search = "exemplo"
    precondition(!key(49) && key(53) && controller.state.search.isEmpty)
    precondition(key(124))
    precondition(controller.currentItem?.text == second.text)
    precondition(key(123) && controller.currentItem?.text == first.text)
    print("OK: shelf built with seven examples, panel without keyboard focus and selection changes.")
    do {
        try await checkIsolation()
        defaults.set(true, forKey: SettingsKey.interactiveLinkPreview)
        for sample in Sample.all {
            precondition(lab.eligible(sample.makeItem()) == sample.url)
            let page = await loadPage(sample.makeItem())
            if sample.url.pathExtension == "mp4" {
                guard let html = page.document else { preconditionFailure("MP4 opened as a page") }
                precondition(html.contains("<video controls") && !html.contains("autoplay"))
                precondition(html.contains("src=\"\(sample.url.absoluteString)\""))
                precondition(lab.displayedHost == sample.url.host())
                let blank = URL(string: "about:blank")!
                let response = URLResponse(url: blank, mimeType: "text/html", expectedContentLength: -1, textEncodingName: nil)
                precondition(lab.navigationPolicy(URLRequest(url: blank), main: true, type: .other, download: false) == .allow)
                precondition(lab.responsePolicy(response, main: true, canShow: true) == .allow)
                precondition(lab.navigationPolicy(URLRequest(url: first.linkURL!), main: true, type: .other, download: false) == .cancel)
                lab.webView(page, didFinish: nil)
                precondition(lab.phase == .ready)
                lab.stop()
                precondition(page.suspended && page.stopped)
            } else {
                precondition(page.document == nil)
            }
        }
        precondition(requests.map(\.url) == Sample.all.filter { $0.url.pathExtension != "mp4" }.map(\.url))
        let movie = Sample("Vídeo", "https://example.org/movie.MP4?a=1&b=2").makeItem()
        let moviePage = await loadPage(movie)
        precondition(moviePage.document?.contains("movie.MP4?a=1&amp;b=2") == true)
        precondition(movie.text == "https://example.org/movie.MP4?a=1&b=2")
        lab.stop()
        precondition(lab.displayedHost == nil)
        precondition(lab.eligible(Sample("Restrito", "https://example.org/movie.mp4?token=abc").makeItem()) == nil)
        print("OK: direct MP4 with controls, no autoplay and shutdown on switching.")
        requests.removeAll()
    } catch { print("Preview rules failed: \(error)"); exit(1) }
    print("OK: session and media gesture in all seven examples.")
    let other = Sample.all[0].makeItem()
    other.text = "http://example.org/artigo"
    precondition(lab.eligible(other)?.absoluteString == "https://example.org/artigo")
    precondition(other.text == "http://example.org/artigo")
    let oldURL = other.linkURL!
    precondition(LinkPreviewService.canApply(oldURL, to: other))
    other.text = "https://example.org/novo"
    precondition(!LinkPreviewService.canApply(oldURL, to: other))
    precondition(LinkPreviewService.canApply(other.linkURL!, to: other))
    print("OK: metadata for the current address")
    other.sensitiveKindRaw = SensitiveKind.apiKey.rawValue
    precondition(lab.eligible(other) == nil)
    lab.select(other, switching: false)
    precondition(lab.phase == .local)
    precondition(!LinkPreviewService.canApply(other.linkURL!, to: other))
    other.sensitiveKindRaw = nil
    for address in ["https://127.0.0.1/", "https://localhost/", "https://intranet.local/", first.text + "?token=abc",
                    "https://developer.mozilla.org:8443/", "https://developer.mozilla.org/login",
                    "https://docs.example.org/read?api-key=demo", "https://docs.example.org/read#code=demo"] {
        other.text = address
        precondition(lab.eligible(other) == nil)
        precondition(!InteractiveLinkPreview.allows(URL(string: address)!))
        lab.select(other, switching: false)
        precondition(lab.phase == .local && requests.isEmpty)
    }
    print("OK: public link eligibility")
    defaults.removeObject(forKey: SettingsKey.interactiveLinkPreview)
    let content = InteractiveLinkView(item: first, preview: lab)
    precondition(InteractiveLinkView.Consent.allCases.map(\.rawValue) == ["local", "interactive"])
    lab.select(first, switching: false)
    try? await Task.sleep(for: .milliseconds(50))
    precondition(lab.phase == .consent)
    lab.stop()
    precondition(defaults.object(forKey: SettingsKey.interactiveLinkPreview) == nil && requests.isEmpty)
    lab.select(first, switching: false)
    try? await Task.sleep(for: .milliseconds(50))
    precondition(lab.phase == .consent && lab.page == nil)
    print("OK: pending consent")
    content.choose(.local)
    try? await Task.sleep(for: .milliseconds(50))
    precondition(lab.phase == .local && lab.page == nil)
    let fresh = InteractiveLinkPreview(defaults: defaults)
    fresh.select(second, switching: false)
    precondition(fresh.phase == .local)
    defaults.set(false, forKey: SettingsKey.linkPreviews)
    content.choose(.interactive)
    precondition(lab.phase == .local && defaults.bool(forKey: SettingsKey.interactiveLinkPreview))
    defaults.set(true, forKey: SettingsKey.linkPreviews)
    lab.select(first, switching: true)
    try? await Task.sleep(for: .milliseconds(300))
    let start = ContinuousClock.now
    lab.select(second, switching: true)
    try? await Task.sleep(for: .milliseconds(350))
    precondition(lab.phase == .waiting && requests.isEmpty)
    while requests.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
    precondition(start.duration(to: loadTimes.last!) >= .milliseconds(500))
    precondition(requests.map(\.url) == [second.linkURL])
    print("OK: selection stable for 500 ms")
    let oldPage = lab.page as! TestPage
    lab.select(first, switching: true)
    precondition(lab.page == nil && oldPage.navigationDelegate == nil && oldPage.uiDelegate == nil)
    precondition(oldPage.stopped && oldPage.suspended)
    lab.webView(oldPage, didFinish: nil)
    precondition(lab.phase == .waiting)
    lab.stop()
    try? await Task.sleep(for: .milliseconds(550))
    precondition(lab.phase == .local && lab.page == nil && requests.count == 1)
    let nextPage = await loadPage(first)
    lab.webView(nextPage, didFinish: nil)
    precondition(lab.phase == .ready)
    defaults.set(false, forKey: SettingsKey.interactiveLinkPreview)
    lab.preferencesChanged(for: first)
    precondition(lab.phase == .local && lab.page == nil && nextPage.navigationDelegate == nil)
    precondition(nextPage.stopped && nextPage.suspended)
    checkPrivacySettings()
    print("OK: preferences and revocation")
    content.choose(.interactive)
    while lab.page == nil { try? await Task.sleep(for: .milliseconds(10)) }
    let closing = lab.page as! TestPage
    PreviewController(links: lab).hide(cardFrame: .zero)
    precondition(lab.page == nil && lab.phase == .local && closing.stopped && closing.suspended)
    let revoked = await loadPage(first)
    defaults.set(false, forKey: SettingsKey.linkPreviews)
    lab.preferencesChanged(for: first)
    precondition(revoked.suspended && revoked.stopped && lab.phase == .local)
    defaults.set(true, forKey: SettingsKey.linkPreviews)
    print("OK: session shutdown")
    let before = ContinuousClock.now
    _ = await loadPage(first)
    precondition(requests.last?.timeoutInterval == 10)
    while lab.phase == .loading { try? await Task.sleep(for: .milliseconds(10)) }
    precondition((.seconds(10)...Duration.seconds(11)).contains(before.duration(to: .now)))
    precondition(lab.phase == .failed("Tempo de espera esgotado.") && lab.page == nil)
    let failed = await loadPage(first)
    lab.webView(failed, didFailProvisionalNavigation: nil, withError: URLError(.notConnectedToInternet))
    precondition(lab.phase == .failed("Não foi possível carregar a página.") && lab.page == nil)
    let terminated = await loadPage(second)
    lab.webViewWebContentProcessDidTerminate(terminated)
    precondition(lab.phase == .failed("O processo da página foi encerrado.") && lab.page == nil)
    for (url, download) in [(first.linkURL!, true), (URL(string: "https://local.lan/")!, false),
                            (URL(string: "https://example.org/?code=abc")!, false)] {
        _ = await loadPage(first)
        precondition(lab.navigationPolicy(URLRequest(url: url), main: true, type: .other, download: download) == .cancel)
        precondition(lab.page == nil && lab.phase == .failed("Este destino não permite prévia."))
    }
    for canShow in [true, false] {
        _ = await loadPage(first)
        let response = HTTPURLResponse(url: first.linkURL!, statusCode: 200, httpVersion: nil,
                                       headerFields: canShow ? ["Content-Disposition": "attachment"] : nil)!
        precondition(lab.responsePolicy(response, main: true, canShow: canShow) == .cancel)
        precondition(lab.page == nil && lab.phase == .failed("O site não permite exibir este conteúdo."))
        precondition(first.linkTitle == Sample.all[0].title && first.text == Sample.all[0].url.absoluteString)
    }
    _ = await loadPage(first)
    let redirect = HTTPURLResponse(url: URL(string: "https://destino.example.org/")!, statusCode: 200,
                                   httpVersion: nil, headerFields: nil)!
    precondition(lab.responsePolicy(redirect, main: true, canShow: true) == .allow)
    precondition(lab.displayedHost == "destino.example.org")
    var opened: URL?
    controller.openLink(first) { opened = $0 }
    precondition(opened == Sample.all[0].url)
    lab.stop()
    print("OK: failure and timeout")
    defaults.removePersistentDomain(forName: suite)
    exit(0)
}

private func checkPrivacySettings() {
    let store = UserDefaults.standard
    let old = store.object(forKey: SettingsKey.interactiveLinkPreview)
    defer { store.set(old, forKey: SettingsKey.interactiveLinkPreview) }
    let control = PrivacySettingsView().interactivePreviewBinding
    for value in [true, false] {
        control.wrappedValue = value
        precondition(store.object(forKey: SettingsKey.interactiveLinkPreview) as? Bool == value)
        precondition(PrivacySettingsView().interactivePreviewBinding.wrappedValue == value)
    }
}

private func checkMetadata() async throws {
    let context = Persistence.container.mainContext
    let item = Sample.all[0].makeItem()
    item.linkPreviewLoaded = false
    context.insert(item)
    try context.save()
    var replies: [CheckedContinuation<(String?, Data?), Never>] = []
    let service = LinkPreviewService { _ in
        await withCheckedContinuation { replies.append($0) }
    }
    var tasks: [Task<Void, Never>] = []
    for path in ["a", "b", "a"] {
        item.text = "https://example.org/\(path)"
        tasks.append(service.fetchIfNeeded(item)!)
        while replies.count < tasks.count { await Task.yield() }
    }
    for i in tasks.indices.reversed() {
        replies[i].resume(returning: ("título \(i)", Data([UInt8(i)])))
        await tasks[i].value
        let uuid = item.uuid
        let descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.uuid == uuid })
        let reader = ModelContext(Persistence.container)
        let saved = try reader.fetch(descriptor).first!
        withExtendedLifetime(reader) {
            precondition(saved.linkPreviewLoaded, "state after response \(i)")
            precondition(saved.linkTitle == "título 2", "title after response \(i)")
            precondition(saved.linkImageData == Data([2]), "image after response \(i)")
        }
    }
    context.delete(item)
    try context.save()
}

private func checkIsolation() async throws {
    for ip in ["0.0.0.0", "127.0.0.1", "10.1.2.3", "172.16.0.1", "172.31.255.255", "192.168.1.1",
               "100.64.0.1", "169.254.169.254", "224.0.0.1", "::", "::1", "fe80::1", "fd00::42",
               "::ffff:127.0.0.1", "2001:db8::1", "2002:7f00:1::"] {
        precondition(!PreviewNetwork.isPublic(NWEndpoint.Host(ip)), ip)
    }
    for ip in ["1.1.1.1", "172.32.0.1", "2606:4700:4700::1111"] {
        precondition(PreviewNetwork.isPublic(NWEndpoint.Host(ip)), ip)
    }
    for host in ["localhost:443", "nas.local:443", "example.org:25", "127.0.0.1:443"] {
        precondition(PreviewNetwork.destination("CONNECT \(host) HTTP/1.1") == nil)
    }
    // The same filter configured in WebKit, with controlled DNS and no external network.
    let resolved = OSAllocatedUnfairLock(initialState: [String]())
    var attempts: [NWEndpoint.Host] = []
    let publicIP = NWEndpoint.Host("1.1.1.1")
    let filter = try PreviewNetwork(resolve: { host in
        resolved.withLock { $0.append(host) }
        switch host {
        case "publico.example.org": return [publicIP]
        case "misto.example.org": return [publicIP, .ipv4(.loopback)]
        default: return [.ipv4(.loopback)]
        }
    }, connectTo: { ip in
        attempts.append(ip)
        return nil // The positive control also stops before reaching the external network.
    })
    defer { filter.stop() }
    let config = URLSessionConfiguration.ephemeral
    config.proxyConfigurations = [try await filter.start()]
    config.timeoutIntervalForResource = 3
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }
    for name in ["privado", "misto", "publico"] {
        let host = "\(name).example.org"
        do {
            _ = try await session.data(from: URL(string: "https://\(host)/")!)
            preconditionFailure("Unexpected response from the test filter")
        } catch {
            precondition(resolved.withLock { $0.contains(host) })
            if name == "publico" {
                precondition(!attempts.isEmpty && attempts.allSatisfy { $0 == publicIP })
            } else {
                precondition(attempts.isEmpty)
            }
        }
    }
    print("OK: network isolation and private resolution rejected")
}

// For the graphical session only: HTML is local, and both test names
// must pass through the WebKit filter before any real visit.
private func probeWebKitFilter() async throws {
    let seen = OSAllocatedUnfairLock(initialState: Set<String>())
    var attempts = 0
    let filter = try PreviewNetwork(resolve: { host in
        seen.withLock { _ = $0.insert(host) }
        return [.ipv4(.loopback)]
    }, connectTo: { _ in attempts += 1; return nil })
    defer { filter.stop() }
    let proxy = try await filter.start()
    let rules = try await InteractiveLinkPreview.rules()
    let page = WKWebView(frame: .zero, configuration: InteractiveLinkPreview.configuration(rules, proxy: proxy))
    defer { page.stopLoading() }
    page.loadHTMLString("""
        <img src="https://imagem.preview.invalid/teste.png"
             onerror="location.replace('https://destino.preview.invalid/')">
        """, baseURL: URL(string: "https://origem.preview.invalid/"))
    for _ in 0..<60 {
        if seen.withLock({ $0.isSuperset(of: ["imagem.preview.invalid", "destino.preview.invalid"]) }) && !page.isLoading {
            guard attempts == 0 else { throw URLError(.cannotLoadFromNetwork) }
            print("WebKit: the subresource and redirect passed through the filter with private DNS.")
            return
        }
        try await Task.sleep(for: .milliseconds(100))
    }
    throw URLError(.cannotLoadFromNetwork)
}

// Exercise the same loading without sending clicks to the Mac.
func probeWebKit() async {
    let suite = "PranchetaDiagnostico.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.register(defaults: [SettingsKey.linkPreviews: true])
    let control = WKWebView()
    control.loadHTMLString("<title>Local control</title><p>No network access.</p>", baseURL: nil)
    try? await Task.sleep(for: .seconds(2))
    print("Offline HTML control: \(control.title ?? "untitled") • progress: \(control.estimatedProgress)")
    do {
        try await probeWebKitFilter()
    } catch {
        print("Could not confirm the WebKit filter. Diagnostics stopped before visiting sites.")
        exit(1)
    }
    var loaded = 0
    for sample in Sample.all {
        let lab = InteractiveLinkPreview(defaults: defaults)
        lab.choose(true, for: sample.makeItem())
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(100))
            if lab.phase != .waiting && lab.phase != .loading { break }
        }
        if sample.url.pathExtension == "mp4", lab.phase == .ready, let page = lab.page {
            // The local document may load even if the remote video fails.
            let check = """
                (() => { const v = document.querySelector('video');
                    return !!v && v.controls && v.paused && !v.error && v.readyState >= 1 && v.videoWidth > 0;
                })()
                """
            var ready = false
            for _ in 0..<50 where lab.phase == .ready {
                if (try? await page.evaluateJavaScript(check)) as? Bool == true { ready = true; break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            if ready { loaded += 1 }
            print("MP4: \(ready ? "metadata loaded and video paused" : "metadata not confirmed before clicking")")
        } else if lab.phase == .ready {
            loaded += 1
        }
        print("\(sample.title): \(lab.phase)")
        lab.stop()
    }
    print("Documents loaded: \(loaded)/\(Sample.all.count). Playback requires a click test.")
    defaults.removePersistentDomain(forName: suite)
    exit(loaded == Sample.all.count ? 0 : 1)
}
