import Foundation

func runSearchQueryTests() {
    section("Filtros da busca")

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 15))!
    func parse(_ text: String) -> SearchQuery { SearchQuery.parse(text, now: now, calendar: calendar) }
    func day(_ d: Int, _ m: Int = 12, _ h: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))!
    }

    // Interpretação
    let q1 = parse("app:slack tipo:imagem erro")
    expect(q1.apps, ["slack"], "app:slack")
    expect(q1.types, ["image"], "tipo:imagem")
    expect(q1.terms, ["erro"], "palavra livre")

    let q2 = parse("app:\"Google Chrome\" \"frase exata\"")
    expect(q2.apps, ["Google Chrome"], "app entre aspas")
    expect(q2.terms, ["frase exata"], "frase entre aspas")

    expect(parse("TIPO:Imagens").types, ["image"], "maiúsculas e plural")
    expect(parse("tipo:sensível").types, ["sensitive"], "tipo:sensível (com acento)")
    expect(parse("tipo:senha").types, ["sensitive"], "tipo:senha")
    expect(parse("https://site.com/a").terms, ["https://site.com/a"], "link não vira filtro")
    expect(parse("reunião 10:30").terms, ["reunião", "10:30"], "horário não vira filtro")
    expect(parse("tipo:banana").terms, ["tipo:banana"], "tipo desconhecido vira palavra")
    expect(parse("app:").isEmpty, true, "app: sem valor (digitando) não filtra")
    expect(parse("app:slack data:hoje").filters.map(\.label), ["App: slack", "Data: hoje"], "etiquetas")

    // Quadro (pinboard)
    let quadro = parse("quadro:\"Links úteis\" erro")
    expect(quadro.boards, ["Links úteis"], "quadro entre aspas")
    expect(quadro.matchesBoard(names: ["links uteis"]), true, "quadro sem acento e maiúscula")
    expect(quadro.matchesBoard(names: ["Outro"]), false, "quadro diferente")
    expect(parse("").matchesBoard(names: []), true, "sem quadro não filtra")

    // Datas
    let hoje = parse("data:hoje")
    expect(hoje.matchesDate(day(14, 12, 1)), true, "data:hoje inclui 00h de hoje")
    expect(hoje.matchesDate(day(13, 12, 23)), false, "data:hoje exclui ontem 23h")
    expect(parse("data:ontem").matchesDate(day(13)), true, "data:ontem")
    expect(parse("data:semana").matchesDate(day(8)), true, "data:semana inclui 6 dias atrás")
    expect(parse("data:semana").matchesDate(day(7)), false, "data:semana exclui 7 dias atrás")
    expect(parse("data:mês").matchesDate(day(20, 11)), true, "data:mês (com acento)")
    expect(parse("data:12/12").matchesDate(day(12)), true, "data:12/12")
    expect(parse("data:12/12").matchesDate(day(13)), false, "data:12/12 exclui dia 13")
    expect(parse("data:2026-12-01").matchesDate(day(1)), true, "data:2026-12-01")
    expect(parse("data:31/02").dateRanges.isEmpty, true, "data inválida não filtra")

    // Conferência de itens
    let q3 = parse("pedido aprovado")
    expect(q3.matchesTerms(in: ["Pedido nº 48213", nil, "foi APROVADO"]), true, "todas as palavras, campos diferentes")
    expect(q3.matchesTerms(in: ["Pedido nº 48213"]), false, "falta uma palavra")
    expect(parse("reuniao").matchesTerms(in: ["Reunião às 10h"]), true, "sem acento acha com acento")
    expect(parse("app:chrome").matchesApp(name: "Google Chrome", bundleID: "com.google.Chrome"), true, "app pelo nome")
    expect(parse("app:slack").matchesApp(name: "Google Chrome", bundleID: nil), false, "app diferente")
    expect(parse("app:slack app:chrome").matchesApp(name: "Slack", bundleID: nil), true, "vários app: (qualquer um)")
    expect(parse("tipo:sensivel").matchesType("text", isSensitive: true), true, "tipo:sensível num texto sensível")

    // Índice de busca (o caminho rápido)
    let index = SearchQuery.buildIndex(["Reunião às 10h com o Cliente", nil, "Slack", "Pedido nº 48213 APROVADO"])
    expect(index.contains("reuniao"), true, "índice sem acento e em minúsculas")
    expect(parse("Reunião cliente").matchesTerms(inIndex: index), true, "índice: palavras com acento e maiúscula")
    expect(parse("aprovado slack").matchesTerms(inIndex: index), true, "índice: campos diferentes")
    expect(parse("aprovado faturado").matchesTerms(inIndex: index), false, "índice: falta uma palavra")
    expect(parse("\"às 10h com\"").matchesTerms(inIndex: index), true, "índice: frase exata")
    expect(parse("app:slack").matchesTerms(inIndex: index), true, "índice: sem palavras livres, aceita")

    // Sugestões
    let apps = ["Slack", "Safari", "Google Chrome", "Ghostty"]
    expect(SearchQuery.suggestions(for: "erro app:s", apps: apps)?.options ?? [],
           ["app:Slack ", "app:Safari "], "sugere apps que começam com s")
    expect(SearchQuery.suggestions(for: "app:goo", apps: apps)?.options ?? [],
           ["app:\"Google Chrome\" "], "nome com espaço vem entre aspas")
    expect(SearchQuery.suggestions(for: "app:chr", apps: apps)?.options ?? [],
           ["app:\"Google Chrome\" "], "trecho no meio do nome (2+ letras)")
    expect(SearchQuery.suggestions(for: "tipo:im", apps: apps)?.options ?? [], ["tipo:imagem "], "sugere tipo")
    expect(SearchQuery.suggestions(for: "data:", apps: apps)?.options.count ?? 0, 4, "data: lista as 4 opções")
    expect(SearchQuery.suggestions(for: "app:slack ", apps: apps) == nil, true, "depois do espaço não sugere")
    expect(SearchQuery.suggestions(for: "erro", apps: apps) == nil, true, "palavra comum não sugere")

    runBilingualSearchTests(now: now, calendar: calendar)
}

/// Filters in English and Portuguese whatever the interface language (AD-004).
func runBilingualSearchTests(now: Date, calendar: Calendar) {
    section("Search filters in English and Portuguese")
    func parse(_ text: String, _ language: AppLanguage = .en) -> SearchQuery {
        SearchQuery.parse(text, now: now, calendar: calendar, language: language)
    }

    // C20: every key becomes one filter of its own kind, with the interface in either language.
    let today = calendar.startOfDay(for: now)
    let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
    let todayRange = SearchQuery.Filter.Kind.date(start: today, end: startOfTomorrow)
    let keys: [(String, SearchQuery.Filter.Kind)] = [
        ("app:Slack", .app("Slack")), ("type:image", .type("image")), ("tipo:imagem", .type("image")),
        ("date:today", todayRange), ("data:hoje", todayRange), ("quando:hoje", todayRange),
        ("board:Work", .board("Work")), ("quadro:Work", .board("Work")), ("pinboard:Work", .board("Work")),
    ]
    let wrongKinds = AppLanguage.allCases.flatMap { language in
        keys.filter { text, kind in
            let query = parse(text, language)
            return query.filters.map(\.kind) != [kind] || !query.terms.isEmpty
        }.map { "\($0.0) (\(language))" }
    }
    expect(wrongKinds, [], "search keys: 9 keys parse in en and pt-BR")

    // C21: English date values give the same ranges as the Portuguese ones.
    func range(_ text: String) -> [SearchQuery.DateRange] { parse(text).dateRanges }
    expect(!range("date:today").isEmpty && range("date:today") == range("data:hoje"), true,
           "date:today equals data:hoje")
    expect(!range("date:yesterday").isEmpty && range("date:yesterday") == range("data:ontem"), true,
           "date:yesterday equals data:ontem")
    expect(!range("date:week").isEmpty && range("date:week") == range("data:semana"), true,
           "date:week equals data:semana")
    expect(!range("date:month").isEmpty && range("date:month") == range("data:mes")
               && range("date:month") == range("data:mês"), true,
           "date:month equals data:mes and data:mês")
    expect(parse("type:image date:yesterday").filters.count, 2, "type:image date:yesterday gives 2 filters")
    let tomorrow = parse("date:tomorrow")
    expect(tomorrow.filters.isEmpty && tomorrow.terms == ["date:tomorrow"], true,
           "date:tomorrow stays a search term")

    // C22: suggestions follow the interface language.
    func options(_ text: String, _ language: AppLanguage) -> [String] {
        SearchQuery.suggestions(for: text, apps: [], language: language)?.options ?? []
    }
    expect(["ap", "ty", "da"].flatMap { options($0, .en) }, ["app:", "type:", "date:"],
           "suggest en: keys app: type: date:")
    expect(options("type:", .en), ["type:text ", "type:link ", "type:image ", "type:file ", "type:sensitive "],
           "suggest en: 5 type values")
    expect(options("date:", .en), ["date:today ", "date:yesterday ", "date:week ", "date:month "],
           "suggest en: 4 date values")
    expect(["ap", "ti", "da"].flatMap { options($0, .ptBR) }, ["app:", "tipo:", "data:"],
           "suggest pt-BR: keys app: tipo: data:")
    expect(options("tipo:", .ptBR), ["tipo:texto ", "tipo:link ", "tipo:imagem ", "tipo:arquivo ", "tipo:sensível "],
           "suggest pt-BR: 5 type values")
    expect(options("data:", .ptBR), ["data:hoje ", "data:ontem ", "data:semana ", "data:mês "],
           "suggest pt-BR: 4 date values")
    expect(SearchQuery.suggestions(for: "ty", apps: [], language: .en)?.completesKey, true,
           "key suggestion is marked as a key")

    // C23: a recognized filter's label follows the interface language.
    expect(parse("tipo:imagem", .en).filters.map(\.label), ["Type: image"], "label en: tipo:imagem is Type: image")
    expect(parse("type:image", .ptBR).filters.map(\.label), ["Tipo: imagem"], "label pt-BR: type:image is Tipo: imagem")
    expect(parse("data:hoje quadro:Work", .en).filters.map(\.label), ["Date: today", "Pinboard: Work"],
           "label en: data:hoje quadro:Work")

    // Filter tokens written by the popover, and matching across languages.
    expect(SearchQuery.token(.type, "image", language: .en), "type:image", "token en: type:image")
    expect(SearchQuery.token(.date, "month", language: .ptBR), "data:mês", "token pt-BR: data:mês")
    expect(SearchQuery.sameFilter("tipo:imagem", "type:image"), true, "tipo:imagem is the same as type:image")
    expect(SearchQuery.sameFilter("data:hoje", "date:yesterday"), false, "data:hoje differs from date:yesterday")
}
