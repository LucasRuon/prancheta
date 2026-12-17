import Foundation

func runSearchQueryTests() {
    section("Search filters")

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 15))!
    func parse(_ text: String) -> SearchQuery { SearchQuery.parse(text, now: now, calendar: calendar) }
    func day(_ d: Int, _ m: Int = 12, _ h: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))!
    }

    // Parsing
    let q1 = parse("app:slack tipo:imagem erro")
    expect(q1.apps, ["slack"], "app:slack")
    expect(q1.types, ["image"], "tipo:imagem")
    expect(q1.terms, ["erro"], "free word")

    let q2 = parse("app:\"Google Chrome\" \"frase exata\"")
    expect(q2.apps, ["Google Chrome"], "quoted app")
    expect(q2.terms, ["frase exata"], "quoted phrase")

    expect(parse("TIPO:Imagens").types, ["image"], "uppercase and plural")
    expect(parse("tipo:sensível").types, ["sensitive"], "accented sensitive type alias")
    expect(parse("tipo:senha").types, ["sensitive"], "tipo:senha")
    expect(parse("https://site.com/a").terms, ["https://site.com/a"], "link does not become a filter")
    expect(parse("reunião 10:30").terms, ["reunião", "10:30"], "time does not become a filter")
    expect(parse("tipo:banana").terms, ["tipo:banana"], "unknown type becomes a word")
    expect(parse("app:").isEmpty, true, "app: without a value (typing) does not filter")
    expect(parse("app:slack data:hoje").filters.map(\.label), ["App: slack", "Data: hoje"], "labels")

    // Board (pinboard)
    let quadro = parse("quadro:\"Links úteis\" erro")
    expect(quadro.boards, ["Links úteis"], "quoted board")
    expect(quadro.matchesBoard(names: ["links uteis"]), true, "board without accents and uppercase")
    expect(quadro.matchesBoard(names: ["Outro"]), false, "different board")
    expect(parse("").matchesBoard(names: []), true, "no board does not filter")

    // Dates
    let hoje = parse("data:hoje")
    expect(hoje.matchesDate(day(14, 12, 1)), true, "data:hoje includes today's early hours")
    expect(hoje.matchesDate(day(13, 12, 23)), false, "data:hoje excludes yesterday at 23:00")
    expect(parse("data:ontem").matchesDate(day(13)), true, "data:ontem")
    expect(parse("data:semana").matchesDate(day(8)), true, "data:semana includes 6 days ago")
    expect(parse("data:semana").matchesDate(day(7)), false, "data:semana excludes 7 days ago")
    expect(parse("data:mês").matchesDate(day(20, 11)), true, "accented month alias")
    expect(parse("data:12/12").matchesDate(day(12)), true, "data:12/12")
    expect(parse("data:12/12").matchesDate(day(13)), false, "data:12/12 excludes day 13")
    expect(parse("data:2026-12-01").matchesDate(day(1)), true, "data:2026-12-01")
    expect(parse("data:31/02").dateRanges.isEmpty, true, "invalid date does not filter")

    // Item matching
    let q3 = parse("pedido aprovado")
    expect(q3.matchesTerms(in: ["Pedido nº 48213", nil, "foi APROVADO"]), true, "all words, different fields")
    expect(q3.matchesTerms(in: ["Pedido nº 48213"]), false, "missing a word")
    expect(parse("reuniao").matchesTerms(in: ["Reunião às 10h"]), true, "unaccented query finds accented text")
    expect(parse("app:chrome").matchesApp(name: "Google Chrome", bundleID: "com.google.Chrome"), true, "app by name")
    expect(parse("app:slack").matchesApp(name: "Google Chrome", bundleID: nil), false, "different app")
    expect(parse("app:slack app:chrome").matchesApp(name: "Slack", bundleID: nil), true, "multiple app: filters (any match)")
    expect(parse("tipo:sensivel").matchesType("text", isSensitive: true), true, "sensitive type alias matches sensitive text")

    // Search index (the fast path)
    let index = SearchQuery.buildIndex(["Reunião às 10h com o Cliente", nil, "Slack", "Pedido nº 48213 APROVADO"])
    expect(index.contains("reuniao"), true, "index is unaccented and lowercase")
    expect(parse("Reunião cliente").matchesTerms(inIndex: index), true, "index: accented and uppercase words")
    expect(parse("aprovado slack").matchesTerms(inIndex: index), true, "index: different fields")
    expect(parse("aprovado faturado").matchesTerms(inIndex: index), false, "index: missing a word")
    expect(parse("\"às 10h com\"").matchesTerms(inIndex: index), true, "index: exact phrase")
    expect(parse("app:slack").matchesTerms(inIndex: index), true, "index: accepts without free words")

    // Suggestions
    let apps = ["Slack", "Safari", "Google Chrome", "Ghostty"]
    expect(SearchQuery.suggestions(for: "erro app:s", apps: apps)?.options ?? [],
           ["app:Slack ", "app:Safari "], "suggests apps starting with s")
    expect(SearchQuery.suggestions(for: "app:goo", apps: apps)?.options ?? [],
           ["app:\"Google Chrome\" "], "name containing a space is quoted")
    expect(SearchQuery.suggestions(for: "app:chr", apps: apps)?.options ?? [],
           ["app:\"Google Chrome\" "], "substring within name (2+ letters)")
    expect(SearchQuery.suggestions(for: "tipo:im", apps: apps)?.options ?? [], ["tipo:imagem "], "suggests type")
    expect(SearchQuery.suggestions(for: "data:", apps: apps)?.options.count ?? 0, 4, "data: lists all 4 options")
    expect(SearchQuery.suggestions(for: "app:slack ", apps: apps) == nil, true, "no suggestions after a space")
    expect(SearchQuery.suggestions(for: "erro", apps: apps) == nil, true, "ordinary word gets no suggestions")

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
    expect(SearchQuery.token(.date, "month", language: .ptBR), "data:mês", "token pt-BR: accented month")
    expect(SearchQuery.sameFilter("tipo:imagem", "type:image"), true, "tipo:imagem is the same as type:image")
    expect(SearchQuery.sameFilter("data:hoje", "date:yesterday"), false, "data:hoje differs from date:yesterday")
}
