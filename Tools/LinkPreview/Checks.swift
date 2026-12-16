import AppKit
import Network
import os
import SwiftData
import WebKit

func checkPrototype() async {
    Task {
        try? await Task.sleep(for: .seconds(15))
        print("Tempo esgotado nas verificações do protótipo.")
        exit(1)
    }
    let suite = "PranchetaTeste.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.register(defaults: [SettingsKey.linkPreviews: true])
    var requests: [URLRequest] = []
    let lab = InteractiveLinkPreview(defaults: defaults) { _, request in requests.append(request) }
    let panel = PreviewPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    precondition(!panel.canBecomeKey && !panel.canBecomeMain)
    let items: [ClipItem]
    do {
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
    controller.state.moveSelection(by: 1)
    precondition(controller.currentItem?.text == second.text)
    print("OK: barra montada com sete exemplos, painel sem foco de teclado e troca de seleção.")
    do {
        try await checkIsolation()
        let filter = try PreviewNetwork()
        defer { filter.stop() }
        let proxy = try await filter.start()
        let rules = try await InteractiveLinkPreview.rules()
        for sample in Sample.all {
            precondition(lab.eligible(sample.makeItem()) == sample.url)
            let config = InteractiveLinkPreview.configuration(rules, proxy: proxy)
            precondition(!config.websiteDataStore.isPersistent)
            precondition(config.websiteDataStore.proxyConfigurations.count == 1)
            precondition(!config.websiteDataStore.proxyConfigurations[0].allowFailover)
            precondition(config.mediaTypesRequiringUserActionForPlayback == .all)
            precondition(!config.preferences.javaScriptCanOpenWindowsAutomatically)
        }
    } catch { print("Falha nas regras da prévia: \(error)"); exit(1) }
    print("OK: sessão e gesto para mídia nos sete exemplos.")
    let other = Sample.all[0].makeItem()
    other.text = "http://example.org/artigo"
    precondition(lab.eligible(other)?.absoluteString == "https://example.org/artigo")
    precondition(other.text == "http://example.org/artigo")
    let oldURL = other.linkURL!
    precondition(LinkPreviewService.canApply(oldURL, to: other))
    other.text = "https://example.org/novo"
    precondition(!LinkPreviewService.canApply(oldURL, to: other))
    precondition(LinkPreviewService.canApply(other.linkURL!, to: other))
    print("OK: metadados do endereço atual")
    other.sensitiveKindRaw = SensitiveKind.apiKey.rawValue
    precondition(lab.eligible(other) == nil)
    precondition(!LinkPreviewService.canApply(other.linkURL!, to: other))
    other.sensitiveKindRaw = nil
    for address in ["https://127.0.0.1/", "https://localhost/", "https://intranet.local/", first.text + "?token=abc",
                    "https://developer.mozilla.org:8443/", "https://developer.mozilla.org/login"] {
        other.text = address
        precondition(lab.eligible(other) == nil)
        precondition(!InteractiveLinkPreview.allows(URL(string: address)!))
    }
    print("OK: elegibilidade de links públicos")
    lab.select(first, switching: false)
    try? await Task.sleep(for: .milliseconds(50))
    precondition(lab.phase == .consent && lab.page == nil)
    print("OK: consentimento pendente")
    lab.choose(false, for: first)
    try? await Task.sleep(for: .milliseconds(50))
    precondition(lab.phase == .local && lab.page == nil)
    let fresh = InteractiveLinkPreview(defaults: defaults)
    fresh.select(second, switching: false)
    precondition(fresh.phase == .local)
    defaults.set(false, forKey: SettingsKey.linkPreviews)
    lab.choose(true, for: first)
    precondition(lab.phase == .local && defaults.bool(forKey: SettingsKey.interactiveLinkPreview))
    defaults.set(true, forKey: SettingsKey.linkPreviews)
    lab.select(first, switching: true)
    try? await Task.sleep(for: .milliseconds(300))
    let start = ContinuousClock.now
    lab.select(second, switching: true)
    try? await Task.sleep(for: .milliseconds(350))
    precondition(lab.phase == .waiting && requests.isEmpty)
    while requests.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
    precondition(start.duration(to: .now) >= .milliseconds(500))
    precondition(requests.map(\.url) == [second.linkURL])
    print("OK: seleção estável por 500 ms")
    let oldPage = lab.page!
    lab.select(first, switching: true)
    precondition(lab.page == nil && oldPage.navigationDelegate == nil && oldPage.uiDelegate == nil)
    lab.webView(oldPage, didFinish: nil)
    precondition(lab.phase == .waiting)
    lab.stop()
    try? await Task.sleep(for: .milliseconds(550))
    precondition(lab.phase == .local && lab.page == nil && requests.count == 1)
    lab.select(first, switching: false)
    while lab.page == nil { try? await Task.sleep(for: .milliseconds(10)) }
    let nextPage = lab.page!
    lab.webView(nextPage, didFinish: nil)
    precondition(lab.phase == .ready)
    defaults.set(false, forKey: SettingsKey.interactiveLinkPreview)
    lab.preferencesChanged(for: first)
    precondition(lab.phase == .local && lab.page == nil && nextPage.navigationDelegate == nil)
    print("OK: preferências e revogação")
    lab.choose(true, for: first)
    while lab.page == nil { try? await Task.sleep(for: .milliseconds(10)) }
    lab.stop()
    precondition(lab.page == nil && lab.phase == .local)
    print("OK: encerramento da sessão")
    lab.select(first, switching: false)
    while lab.page == nil { try? await Task.sleep(for: .milliseconds(10)) }
    precondition(requests.last?.timeoutInterval == 10 && InteractiveLinkPreview.timeout == .seconds(10))
    lab.timedOut()
    precondition(lab.phase == .failed("Tempo de espera esgotado.") && lab.page == nil)
    lab.select(second, switching: false)
    while lab.page == nil { try? await Task.sleep(for: .milliseconds(10)) }
    lab.webViewWebContentProcessDidTerminate(lab.page!)
    precondition(lab.phase == .failed("O processo da página foi encerrado.") && lab.page == nil)
    print("OK: falha e tempo limite")
    defaults.removePersistentDomain(forName: suite)
    exit(0)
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
    // O mesmo filtro configurado no WebKit, com DNS controlado, sem rede externa.
    let resolved = OSAllocatedUnfairLock(initialState: [String]())
    let filter = try PreviewNetwork { host in
        resolved.withLock { $0.append(host) }
        return [.ipv4(.loopback)]
    }
    defer { filter.stop() }
    let config = URLSessionConfiguration.ephemeral
    config.proxyConfigurations = [try await filter.start()]
    config.timeoutIntervalForResource = 3
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }
    do {
        _ = try await session.data(from: URL(string: "https://preview-check.example.org/")!)
        preconditionFailure("Conexão privada aceita")
    } catch {
        precondition(resolved.withLock { $0.contains("preview-check.example.org") })
    }
    print("OK: isolamento de rede e resolução privada recusada")
}

// Exercita o mesmo carregamento sem precisar enviar cliques ao Mac.
func probeWebKit() async {
    let suite = "PranchetaDiagnostico.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.register(defaults: [SettingsKey.linkPreviews: true])
    let control = WKWebView()
    control.loadHTMLString("<title>Controle local</title><p>Sem acesso à rede.</p>", baseURL: nil)
    try? await Task.sleep(for: .seconds(2))
    print("Controle HTML sem rede: \(control.title ?? "sem título") • progresso: \(control.estimatedProgress)")
    var loaded = 0
    for sample in Sample.all {
        let lab = InteractiveLinkPreview(defaults: defaults)
        lab.choose(true, for: sample.makeItem())
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(100))
            if lab.phase != .waiting && lab.phase != .loading { break }
        }
        if lab.phase == .ready { loaded += 1 }
        print("\(sample.title): \(lab.phase)")
        lab.stop()
    }
    print("Documentos carregados: \(loaded)/\(Sample.all.count). Reprodução exige teste com clique.")
    defaults.removePersistentDomain(forName: suite)
    exit(loaded == Sample.all.count ? 0 : 1)
}
