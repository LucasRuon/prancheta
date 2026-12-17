import Foundation

func runLinkSafetyTests() {
    section("Web links")
    expect(LinkSafety.isWebLink("https://developer.apple.com/swiftui"), true, "https")
    expect(LinkSafety.isWebLink("file:///System/Applications/Calculator.app"), false, "file:// is not a web link")
    expect(LinkSafety.isWebLink("x-apple.systempreferences:com.apple"), false, "app scheme")
    expect(LinkSafety.isWebLink("https://exemplo.com e mais texto"), false, "text with spaces")

    func preview(_ text: String) -> Bool { URL(string: text).map(LinkSafety.shouldFetchPreview) ?? false }

    section("Preview: allowed to fetch")
    expect(preview("https://developer.apple.com/documentation/swiftui"), true, "documentation")
    expect(preview("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42"), true, "YouTube video")
    expect(preview("https://g1.globo.com/economia/noticia/2026/12/14/como-fazer-bolo-de-chocolate-2024.ghtml"), true, "news article with a slug")
    expect(preview("https://github.com/LucasRuon/prancheta/pull/12"), true, "GitHub PR")

    section("Preview: local network")
    expect(preview("http://192.168.0.1/admin/reboot"), false, "router by IP")
    expect(preview("http://localhost:3000/api/limpar"), false, "localhost")
    expect(preview("http://[::1]:8080/"), false, "local IPv6")
    expect(preview("http://nas.local/fotos"), false, ".local")
    expect(preview("http://intranet/wiki"), false, "name without a dot")
    expect(preview("http://100.96.207.96/"), false, "Tailscale IP")
    expect(preview("https://macmini.tail1234.ts.net/"), false, "Tailscale MagicDNS")
    expect(preview("https://usuario:senha@exemplo.com/"), false, "username and password in link")

    section("Preview: single-use links or credentials")
    expect(preview("https://app.exemplo.com/reset-password?email=a@b.com"), false, "password reset")
    expect(preview("https://exemplo.com/auth/callback?code=abc123"), false, "OAuth callback")
    expect(preview("https://exemplo.com/entrar?token=abc"), false, "token parameter")
    expect(preview("https://bucket.s3.amazonaws.com/a.pdf?X-Amz-Signature=deadbeef"), false, "AWS signed URL")
    expect(preview("https://exemplo.com/l/8f3KqZ29xLmP04vRtY7wAbCd"), false, "token in path")
    expect(preview("https://exemplo.com/confirmar/550e8400-e29b-41d4-a716-446655440000"), false, "confirmation with UUID")
    expect(preview("https://exemplo.com/app#access_token=abc&type=bearer"), false, "token in fragment")
    expect(preview("https://exemplo.com/?API-Key=abc"), false, "API key with hyphen")
    expect(preview("https://exemplo.com/app#code=abc"), false, "code in fragment")
    expect(preview("https://exemplo.com/#/pagina?lang=pt&code=abc"), false, "code in app route")
    expect(preview("https://exemplo.com/doc#page=4"), true, "anchor without credentials")
}
