import Foundation

func runLinkCleanerTests() {
    section("Clean links")

    func check(_ input: String, _ expected: String?, _ note: String = "") {
        expect(LinkCleaner.clean(input) ?? "(unchanged)", expected ?? "(unchanged)",
               note.isEmpty ? input : "\(note)")
    }

    check("https://loja.com/produto?utm_source=insta&utm_medium=bio&utm_campaign=natal",
          "https://loja.com/produto", "only UTMs: removes the ?")
    check("https://loja.com/busca?q=tenis&utm_source=google&cor=azul",
          "https://loja.com/busca?q=tenis&cor=azul", "keeps other parameters in order")
    check("https://site.com/?fbclid=IwAR123abc", "https://site.com/", "fbclid")
    check("https://site.com/p?gclid=Cj0KCQ&gad_source=1&id=7", "https://site.com/p?id=7", "gclid + gad_source")
    check("https://site.com/p?UTM_Source=x&id=7", "https://site.com/p?id=7", "uppercase")
    check("https://site.com/p?id=7&utm_source=x#secao", "https://site.com/p?id=7#secao", "keeps the #")
    check("https://site.com/p?nome=Jo%C3%A3o&utm_source=x", "https://site.com/p?nome=Jo%C3%A3o", "keeps encoding")
    check("https://www.youtube.com/watch?v=dQw4w9WgXcQ&si=AbC123", "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "YouTube si")
    check("https://youtu.be/dQw4w9WgXcQ?si=AbC123", "https://youtu.be/dQw4w9WgXcQ", "youtu.be si")
    check("https://open.spotify.com/track/abc?si=xyz", "https://open.spotify.com/track/abc", "Spotify si")
    check("https://www.instagram.com/p/Cabc/?igsh=MWQ1ZGUxMzBkMA==", "https://www.instagram.com/p/Cabc/", "Instagram igsh")
    check("https://l.facebook.com/l.php?u=https%3A%2F%2Floja.com%2Fpromo%3Futm_source%3Dfb&h=AT0",
          "https://loja.com/promo", "Facebook redirect")
    check("https://l.instagram.com/?u=https%3A%2F%2Floja.com%2F&e=AT0", "https://loja.com/", "Instagram redirect")
    check("https://www.google.com/url?q=https://site.com/artigo&sa=D&ust=123", "https://site.com/artigo", "Google redirect")

    // Must not change
    check("https://site.com/p?id=7&ref=menu", nil, "ref is legitimate")
    check("https://www.amazon.com.br/dp/B0?tag=afiliado-20", nil, "affiliate tag stays")
    check("https://site.com/p?si=1", nil, "si outside YouTube/Spotify")
    check("https://site.com/sem-parametros", nil, "link without parameters")
    check("texto qualquer", nil, "not a link")

    expect(LinkCleaner.trackerCount("https://a.com/?utm_source=x&utm_medium=y&fbclid=z&id=1"), 3, "tracker count")
    expect(LinkCleaner.trackerCount("https://a.com/?id=1"), 0, "count without trackers")
}
