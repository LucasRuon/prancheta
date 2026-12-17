import Foundation

/// Safety rules for copied links.
///
/// Foundation only, with nothing from the app: testable in isolation.
nonisolated enum LinkSafety {
    /// A web address (http or https) alone, without spaces.
    static func isWebLink(_ string: String) -> Bool {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace),
              let url = URL(string: trimmed)
        else { return false }
        return isWebURL(url)
    }

    static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), !host.isEmpty
        else { return false }
        return true
    }

    // MARK: - Link previews

    /// Whether Prancheta may open the page automatically to fetch a preview.
    ///
    /// A preview accesses the page without a click. Exclude:
    /// - the local network (router, `localhost`, `.local`, IP addresses), so the
    ///   app does not trigger anything on your network;
    /// - links that look single-use or carry credentials (login
    ///   links, password resets, confirmations, signed URLs), because
    ///   fetching a preview could consume the link before you use it.
    static func shouldFetchPreview(_ url: URL) -> Bool {
        guard isWebURL(url), url.user == nil, url.password == nil,
              let host = url.host(percentEncoded: false)
        else { return false }
        if isLocalHost(host) { return false }
        if looksLikeCredentialLink(url) { return false }
        return true
    }

    /// Local network names and IP addresses written directly in the link.
    static func isLocalHost(_ rawHost: String) -> Bool {
        var host = rawHost.lowercased()
        if host.hasPrefix("[") { host = String(host.dropFirst().prefix { $0 != "]" }) }
        while host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty else { return true }

        // IP address (IPv4 or IPv6): public sites almost never use these, and this
        // is how routers and other network devices are reached.
        if host.contains(":") { return true }
        if host.split(separator: ".").allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) { return true }

        // A name without a dot ("intranet", "nas") only exists on the local network.
        guard host.contains(".") else { return true }
        let localSuffixes = [".localhost", ".local", ".lan", ".home", ".home.arpa", ".internal", ".intranet", ".corp", ".ts.net"]
        return host == "localhost" || localSuffixes.contains { host.hasSuffix($0) }
    }

    /// Parameters that commonly carry credentials or single-use codes.
    private static let credentialParameterParts = [
        "token", "secret", "signature", "password", "passwd", "apikey", "api_key", "api-key",
        "auth", "session", "ticket", "nonce", "otp", "magic", "credential",
    ]
    private static let credentialParameterNames: Set<String> = [
        "code", "key", "sig", "sid", "state", "reset", "hash", "jwt", "pin",
    ]
    /// Path segments typical of login, confirmation and reset links.
    private static let credentialPathWords: Set<String> = [
        "reset", "verify", "verification", "confirm", "confirmation", "magic", "login", "signin",
        "sign-in", "sign_in", "logout", "unsubscribe", "activate", "activation", "invite",
        "invitation", "auth", "oauth", "callback", "token", "password", "recover", "recovery",
        "redefinir", "recuperar", "confirmar", "ativar", "convite", "descadastrar",
    ]

    static func looksLikeCredentialLink(_ url: URL) -> Bool {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

        for item in components?.queryItems ?? [] {
            let name = item.name.lowercased()
            if credentialParameterNames.contains(name)
                || credentialParameterParts.contains(where: { name.contains($0) }) { return true }
            if let value = item.value, hasRandomToken(value) { return true }
        }

        let segments = url.pathComponents.map { $0.lowercased() }.filter { $0 != "/" }
        if segments.contains(where: { segment in
            credentialPathWords.contains(segment)
                || credentialPathWords.contains(where: { segment.hasPrefix($0 + "-") || segment.hasPrefix($0 + "_") })
        }) { return true }
        if segments.contains(where: hasRandomToken) { return true }

        if let fragment = url.fragment(percentEncoded: false), fragment.contains("=") {
            let lower = fragment.lowercased()
            if credentialParameterParts.contains(where: lower.contains) { return true }
            for pair in lower.split(whereSeparator: { $0 == "&" || $0 == "?" }) {
                let parts = pair.split(separator: "=", maxSplits: 1)
                if parts.count == 2, credentialParameterNames.contains(String(parts[0]))
                    || hasRandomToken(String(parts[1])) { return true }
            }
        }
        return false
    }

    /// A run of 24 or more consecutive letters and numbers, mixing both:
    /// it looks like a token. Words in a readable address ("how-to-bake-cake-2024")
    /// stay short because they are separated by hyphens.
    static func hasRandomToken(_ text: String) -> Bool {
        var run = 0, hasLetter = false, hasDigit = false
        for scalar in text.unicodeScalars {
            if scalar.isASCII, CharacterSet.alphanumerics.contains(scalar) {
                run += 1
                if CharacterSet.decimalDigits.contains(scalar) { hasDigit = true } else { hasLetter = true }
                if run >= 24, hasLetter, hasDigit { return true }
            } else {
                run = 0; hasLetter = false; hasDigit = false
            }
        }
        return false
    }
}
