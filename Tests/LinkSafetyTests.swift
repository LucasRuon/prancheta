import Foundation

func runLinkSafetyTests() {
    section("Links da web")
    expect(LinkSafety.isWebLink("https://developer.apple.com/swiftui"), true, "https")
    expect(LinkSafety.isWebLink("file:///System/Applications/Calculator.app"), false, "file:// não é link")
    expect(LinkSafety.isWebLink("x-apple.systempreferences:com.apple"), false, "esquema de app")
    expect(LinkSafety.isWebLink("https://exemplo.com e mais texto"), false, "texto com espaço")

    func preview(_ text: String) -> Bool { URL(string: text).map(LinkSafety.shouldFetchPreview) ?? false }

    section("Prévia: pode buscar")
    expect(preview("https://developer.apple.com/documentation/swiftui"), true, "documentação")
    expect(preview("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42"), true, "vídeo do YouTube")
    expect(preview("https://g1.globo.com/economia/noticia/2026/12/14/como-fazer-bolo-de-chocolate-2024.ghtml"), true, "notícia com slug")
    expect(preview("https://github.com/LucasRuon/prancheta/pull/12"), true, "PR do GitHub")

    section("Prévia: rede local")
    expect(preview("http://192.168.0.1/admin/reboot"), false, "roteador por IP")
    expect(preview("http://localhost:3000/api/limpar"), false, "localhost")
    expect(preview("http://[::1]:8080/"), false, "IPv6 local")
    expect(preview("http://nas.local/fotos"), false, ".local")
    expect(preview("http://intranet/wiki"), false, "nome sem ponto")
    expect(preview("http://100.96.207.96/"), false, "IP da Tailscale")
    expect(preview("https://macmini.tail1234.ts.net/"), false, "MagicDNS da Tailscale")
    expect(preview("https://usuario:senha@exemplo.com/"), false, "usuário e senha no link")

    section("Prévia: links de uso único ou com credencial")
    expect(preview("https://app.exemplo.com/reset-password?email=a@b.com"), false, "redefinir senha")
    expect(preview("https://exemplo.com/auth/callback?code=abc123"), false, "callback OAuth")
    expect(preview("https://exemplo.com/entrar?token=abc"), false, "parâmetro token")
    expect(preview("https://bucket.s3.amazonaws.com/a.pdf?X-Amz-Signature=deadbeef"), false, "URL assinada da AWS")
    expect(preview("https://exemplo.com/l/8f3KqZ29xLmP04vRtY7wAbCd"), false, "token no caminho")
    expect(preview("https://exemplo.com/confirmar/550e8400-e29b-41d4-a716-446655440000"), false, "confirmar com UUID")
    expect(preview("https://exemplo.com/app#access_token=abc&type=bearer"), false, "token no fragmento")
    expect(preview("https://exemplo.com/?API-Key=abc"), false, "chave de API com hífen")
    expect(preview("https://exemplo.com/app#code=abc"), false, "código no fragmento")
    expect(preview("https://exemplo.com/#/pagina?lang=pt&code=abc"), false, "código em rota de aplicativo")
    expect(preview("https://exemplo.com/doc#page=4"), true, "âncora sem credencial")
}
