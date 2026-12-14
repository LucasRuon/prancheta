import Foundation

/// Tira parâmetros de rastreamento de links (utm_*, fbclid, gclid...) e
/// desembrulha links de redirecionamento (Facebook, Instagram, Google).
///
/// Só Foundation, sem nada do app: dá para testar isolado.
nonisolated enum LinkCleaner {
    /// Parâmetros de rastreamento conhecidos (comparação sem diferenciar maiúsculas).
    static let trackingParameters: Set<String> = [
        // Anúncios: Google, Meta, Microsoft, TikTok, X, LinkedIn, Yandex
        "gclid", "gclsrc", "gbraid", "wbraid", "dclid", "gad_source", "srsltid",
        "fbclid", "igshid", "igsh", "msclkid", "ttclid", "twclid", "li_fat_id", "yclid",
        // E-mail marketing: Mailchimp, HubSpot, Marketo, Vero
        "mc_cid", "mc_eid", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking",
        "mkt_tok", "vero_id", "vero_conv",
        // Analytics e afins
        "_ga", "_gl", "_ke", "ef_id", "s_cid", "rb_clickid", "ref_src", "ref_url", "spm",
    ]

    /// Famílias de parâmetros (utm_source, utm_medium...; Matomo; HubSpot Ads).
    static let trackingPrefixes = ["utm_", "mtm_", "pk_", "hsa_", "oly_"]

    /// Parâmetros que só são rastreio em certos sites ("si" de compartilhamento).
    static let siteSpecificParameters: [String: Set<String>] = [
        "youtube.com": ["si", "feature", "pp"],
        "youtu.be": ["si", "feature"],
        "spotify.com": ["si", "context"],
        "instagram.com": ["utm_source", "igsh", "img_index"],
    ]

    /// Link limpo, ou `nil` se não havia nada para tirar.
    static func clean(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed), components.host != nil else { return nil }

        // Links de redirecionamento: troca pelo destino real (e limpa ele também).
        if let target = redirectTarget(components) {
            return clean(target) ?? target
        }

        guard let items = components.percentEncodedQueryItems, !items.isEmpty else { return nil }
        let host = components.host?.lowercased() ?? ""
        let kept = items.filter { !isTracking($0.name, host: host) }
        guard kept.count < items.count else { return nil }

        components.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return components.string
    }

    /// Quantos rastreadores o link tem (para mostrar no card).
    static func trackerCount(_ text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed) else { return 0 }
        if redirectTarget(components) != nil { return 1 }
        let host = components.host?.lowercased() ?? ""
        return (components.queryItems ?? []).filter { isTracking($0.name, host: host) }.count
    }

    static func isTracking(_ name: String, host: String) -> Bool {
        let lower = name.lowercased()
        if trackingParameters.contains(lower) { return true }
        if trackingPrefixes.contains(where: { lower.hasPrefix($0) }) { return true }
        for (site, names) in siteSpecificParameters where host == site || host.hasSuffix("." + site) {
            if names.contains(lower) { return true }
        }
        return false
    }

    /// Destino de links como l.facebook.com/l.php?u=…, l.instagram.com/?u=…
    /// e google.com/url?q=….
    private static func redirectTarget(_ components: URLComponents) -> String? {
        let host = components.host?.lowercased() ?? ""
        let path = components.path
        let parameter: String
        switch true {
        case ["l.facebook.com", "lm.facebook.com", "l.messenger.com"].contains(host) && path == "/l.php":
            parameter = "u"
        case host == "l.instagram.com":
            parameter = "u"
        case (host == "google.com" || host.hasSuffix(".google.com") || host.hasPrefix("google.") || host.contains(".google."))
            && path == "/url":
            parameter = components.queryItems?.contains(where: { $0.name == "q" }) == true ? "q" : "url"
        default:
            return nil
        }
        guard let value = components.queryItems?.first(where: { $0.name == parameter })?.value,
              let target = URLComponents(string: value), target.scheme?.hasPrefix("http") == true
        else { return nil }
        return value
    }
}
