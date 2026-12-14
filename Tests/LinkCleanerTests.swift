import Foundation

func runLinkCleanerTests() {
    section("Limpar links")

    func check(_ input: String, _ expected: String?, _ note: String = "") {
        expect(LinkCleaner.clean(input) ?? "(sem mudança)", expected ?? "(sem mudança)",
               note.isEmpty ? input : "\(note)")
    }

    check("https://loja.com/produto?utm_source=insta&utm_medium=bio&utm_campaign=natal",
          "https://loja.com/produto", "só UTMs: some o ?")
    check("https://loja.com/busca?q=tenis&utm_source=google&cor=azul",
          "https://loja.com/busca?q=tenis&cor=azul", "mantém os outros na ordem")
    check("https://site.com/?fbclid=IwAR123abc", "https://site.com/", "fbclid")
    check("https://site.com/p?gclid=Cj0KCQ&gad_source=1&id=7", "https://site.com/p?id=7", "gclid + gad_source")
    check("https://site.com/p?UTM_Source=x&id=7", "https://site.com/p?id=7", "maiúsculas")
    check("https://site.com/p?id=7&utm_source=x#secao", "https://site.com/p?id=7#secao", "mantém o #")
    check("https://site.com/p?nome=Jo%C3%A3o&utm_source=x", "https://site.com/p?nome=Jo%C3%A3o", "mantém a codificação")
    check("https://www.youtube.com/watch?v=dQw4w9WgXcQ&si=AbC123", "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "YouTube si")
    check("https://youtu.be/dQw4w9WgXcQ?si=AbC123", "https://youtu.be/dQw4w9WgXcQ", "youtu.be si")
    check("https://open.spotify.com/track/abc?si=xyz", "https://open.spotify.com/track/abc", "Spotify si")
    check("https://www.instagram.com/p/Cabc/?igsh=MWQ1ZGUxMzBkMA==", "https://www.instagram.com/p/Cabc/", "Instagram igsh")
    check("https://l.facebook.com/l.php?u=https%3A%2F%2Floja.com%2Fpromo%3Futm_source%3Dfb&h=AT0",
          "https://loja.com/promo", "redirecionamento do Facebook")
    check("https://l.instagram.com/?u=https%3A%2F%2Floja.com%2F&e=AT0", "https://loja.com/", "redirecionamento do Instagram")
    check("https://www.google.com/url?q=https://site.com/artigo&sa=D&ust=123", "https://site.com/artigo", "redirecionamento do Google")

    // Não pode mexer
    check("https://site.com/p?id=7&ref=menu", nil, "ref é legítimo")
    check("https://www.amazon.com.br/dp/B0?tag=afiliado-20", nil, "tag de afiliado fica")
    check("https://site.com/p?si=1", nil, "si fora do YouTube/Spotify")
    check("https://site.com/sem-parametros", nil, "link sem parâmetros")
    check("texto qualquer", nil, "não é link")

    expect(LinkCleaner.trackerCount("https://a.com/?utm_source=x&utm_medium=y&fbclid=z&id=1"), 3, "contagem de rastreadores")
    expect(LinkCleaner.trackerCount("https://a.com/?id=1"), 0, "contagem sem rastreadores")
}
