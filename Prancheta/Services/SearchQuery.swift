import Foundation

/// Busca com filtros: `app:slack tipo:imagem data:hoje "frase exata" palavra`.
///
/// Só Foundation, sem nada do app: dá para testar isolado.
nonisolated struct SearchQuery: Equatable, Sendable {
    /// Um filtro reconhecido, com o trecho original (para mostrar como etiqueta e remover).
    struct Filter: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            case app(String)
            case type(String) // text, link, image, file, sensitive
            case date(start: Date, end: Date)
            case board(String)
        }
        let kind: Kind
        let label: String
        let raw: String
    }

    struct DateRange: Equatable, Sendable {
        let start: Date
        let end: Date
    }

    var filters: [Filter] = [] {
        didSet {
            // Separados uma vez aqui, e não a cada item conferido (a busca passa por milhares).
            apps = filters.compactMap { if case .app(let name) = $0.kind { name } else { nil } }
            types = filters.compactMap { if case .type(let type) = $0.kind { type } else { nil } }
            boards = filters.compactMap { if case .board(let name) = $0.kind { name } else { nil } }
            dateRanges = filters.compactMap {
                if case .date(let start, let end) = $0.kind { DateRange(start: start, end: end) } else { nil }
            }
        }
    }
    /// Palavras e frases livres; todas precisam aparecer.
    var terms: [String] = [] {
        didSet { termBytes = terms.map { Array(Self.fold($0).utf8) } }
    }

    private(set) var apps: [String] = []
    private(set) var types: [String] = []
    private(set) var dateRanges: [DateRange] = []
    private(set) var boards: [String] = []
    /// As palavras em minúsculas e sem acento, em bytes, prontas para o `memmem`.
    private(set) var termBytes: [[UInt8]] = []

    var isEmpty: Bool { filters.isEmpty && terms.isEmpty }
    var hasTerms: Bool { !terms.isEmpty }

    /// The filter keys. Every key is accepted in English and in Portuguese
    /// whatever the interface language (AD-004); suggestions and labels use
    /// the interface language.
    enum Key: CaseIterable, Sendable {
        case app, type, date, board

        /// Every spelling the search accepts.
        var aliases: [String] {
            switch self {
            case .app: ["app"]
            case .type: ["type", "tipo"]
            case .date: ["date", "data", "quando"]
            case .board: ["board", "quadro", "pinboard"]
            }
        }

        /// The spelling written and suggested in each interface language.
        func name(in language: AppLanguage) -> String {
            switch (self, language) {
            case (.app, _): "app"
            case (.type, .en): "type"
            case (.type, .ptBR): "tipo"
            case (.date, .en): "date"
            case (.date, .ptBR): "data"
            case (.board, .en): "board"
            case (.board, .ptBR): "quadro"
            }
        }

        /// The start of a filter's label ("Type: image").
        func title(in language: AppLanguage) -> String {
            switch (self, language) {
            case (.app, _): "App"
            case (.type, .en): "Type"
            case (.type, .ptBR): "Tipo"
            case (.date, .en): "Date"
            case (.date, .ptBR): "Data"
            case (.board, .en): "Pinboard"
            case (.board, .ptBR): "Quadro"
            }
        }

        init?(alias: String) {
            guard let key = Key.allCases.first(where: { $0.aliases.contains(alias) }) else { return nil }
            self = key
        }
    }

    /// Keys offered while typing (the board is picked in the filter popover).
    static func suggestedKeys(_ language: AppLanguage) -> [String] {
        [Key.app, .type, .date].map { $0.name(in: language) }
    }

    /// `type:image` / `tipo:imagem`: a filter written in the interface language.
    /// `value` is the canonical type or date ("image", "today") or a name for `app` and `board`.
    static func token(_ key: Key, _ value: String, language: AppLanguage) -> String {
        let written: String
        switch key {
        case .type: written = typeNames[language]?[value] ?? value
        case .date: written = dateNames[language]?[value] ?? value
        case .app, .board: written = value.contains(" ") ? "\"\(value)\"" : value
        }
        return key.name(in: language) + ":" + written
    }

    /// Two filter tokens mean the same filter (`tipo:imagem` and `type:image`).
    static func sameFilter(_ first: String, _ second: String) -> Bool {
        if fold(first) == fold(second) { return true }
        let a = parse(first).filters, b = parse(second).filters
        return a.count == 1 && b.count == 1 && a[0].kind == b[0].kind
    }

    // MARK: - Interpretar

    /// `language` sets the labels; filters are read in both languages.
    /// The default keeps the Portuguese labels of the earlier versions.
    static func parse(_ input: String, now: Date = .now, calendar: Calendar = .current,
                      language: AppLanguage = .ptBR) -> SearchQuery {
        var query = SearchQuery()
        for token in tokenize(input) {
            guard let (key, value) = splitKey(token), !value.isEmpty else {
                // Sem filtro reconhecido (ou "app:" ainda sem valor enquanto digita).
                if splitKey(token) == nil { query.terms.append(unquote(token)) }
                continue
            }
            let title = key.title(in: language)
            switch key {
            case .app:
                query.filters.append(Filter(kind: .app(value), label: "\(title): \(value)", raw: token))
            case .type:
                if let type = typeAliases[fold(value)] {
                    let name = typeNames[language]?[type] ?? value
                    query.filters.append(Filter(kind: .type(type), label: "\(title): \(name)", raw: token))
                } else {
                    query.terms.append(unquote(token))
                }
            case .board:
                query.filters.append(Filter(kind: .board(value), label: "\(title): \(value)", raw: token))
            case .date:
                if let range = dateRange(for: value, now: now, calendar: calendar) {
                    let name = dateAliases[fold(value)].flatMap { dateNames[language]?[$0] } ?? value
                    query.filters.append(Filter(kind: .date(start: range.start, end: range.end),
                                                label: "\(title): \(name)", raw: token))
                } else {
                    query.terms.append(unquote(token))
                }
            }
        }
        return query
    }

    // MARK: - Conferir um item

    /// Junta os campos de um item num índice de busca (minúsculas, sem acento).
    /// Calculado uma vez quando o item muda, deixa a busca muito mais rápida.
    static func buildIndex(_ fields: [String?]) -> String {
        fold(fields.compactMap { $0 }.joined(separator: "\n"))
    }

    /// Texto, usando o índice pronto: procura de bytes com `memmem` (função do
    /// sistema, em C), sem tratar acentos e maiúsculas a cada letra digitada.
    /// Em 15 mil itens leva poucos milissegundos.
    func matchesTerms(inIndex index: String) -> Bool {
        guard !termBytes.isEmpty else { return true }
        var haystack = index
        return haystack.withUTF8 { buffer in
            termBytes.allSatisfy { needle in
                needle.isEmpty || needle.withUnsafeBytes { term in
                    buffer.count >= term.count
                        && memmem(buffer.baseAddress, buffer.count, term.baseAddress, term.count) != nil
                }
            }
        }
    }

    /// Texto: todas as palavras precisam aparecer em algum dos campos.
    func matchesTerms(in fields: [String?]) -> Bool {
        let available = fields.compactMap { $0 }
        return terms.allSatisfy { term in
            available.contains { $0.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// App: basta bater com um dos `app:` (nome ou bundle id).
    func matchesApp(name: String?, bundleID: String?) -> Bool {
        guard !apps.isEmpty else { return true }
        return apps.contains { app in
            [name, bundleID].compactMap { $0 }.contains {
                $0.range(of: app, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
    }

    func matchesType(_ type: String, isSensitive: Bool) -> Bool {
        guard !types.isEmpty else { return true }
        return types.contains { $0 == type || ($0 == "sensitive" && isSensitive) }
    }

    /// Quadro (pinboard): basta o item estar em um dos `quadro:`.
    func matchesBoard(names: [String]) -> Bool {
        guard !boards.isEmpty else { return true }
        return boards.contains { board in
            names.contains { SearchQuery.fold($0) == SearchQuery.fold(board) }
        }
    }

    func matchesDate(_ date: Date) -> Bool {
        guard !dateRanges.isEmpty else { return true }
        return dateRanges.contains { date >= $0.start && date < $0.end }
    }

    // MARK: - Sugestões enquanto digita

    struct Suggestions: Equatable, Sendable {
        /// O trecho final da busca que será trocado ("app:sl").
        let replacing: String
        /// Textos completos para colocar no lugar ("app:Slack ").
        let options: [String]
        /// The options complete a key ("ty" → "type:"): Tab takes them, Return still pastes.
        var completesKey = false
    }

    /// Se a última palavra é `app:`, `tipo:` ou `data:` (com ou sem começo de valor), sugere valores.
    /// Without a key yet, two or more letters that start a key suggest the key ("ty" → "type:").
    static func suggestions(for input: String, apps: [String], language: AppLanguage = .ptBR) -> Suggestions? {
        guard let last = tokenize(input).last, !input.hasSuffix(" ") else { return nil }
        guard let (key, typed) = splitKey(last) else { return keySuggestions(for: last, language: language) }
        let written = last[..<(last.firstIndex(of: ":") ?? last.endIndex)]

        let candidates: [String]
        switch key {
        case .app: candidates = apps
        case .type: candidates = ["text", "link", "image", "file", "sensitive"].compactMap { typeNames[language]?[$0] }
        case .date: candidates = ["today", "yesterday", "week", "month"].compactMap { dateNames[language]?[$0] }
        case .board: return nil
        }

        // Primeiro quem começa com o que foi digitado; a partir de 2 letras,
        // também quem tem o trecho no meio ("chr" acha "Google Chrome").
        let typedFolded = fold(typed)
        let open = candidates.filter { fold($0) != typedFolded }
        let starting = open.filter { typedFolded.isEmpty || fold($0).hasPrefix(typedFolded) }
        let containing = typedFolded.count >= 2
            ? open.filter { !fold($0).hasPrefix(typedFolded) && fold($0).contains(typedFolded) } : []
        let matches = (starting + containing).prefix(6)
        guard !matches.isEmpty else { return nil }
        let options = matches.map { value in
            "\(written):" + (value.contains(" ") ? "\"\(value)\"" : value) + " "
        }
        return Suggestions(replacing: last, options: Array(options))
    }

    private static func keySuggestions(for word: String, language: AppLanguage) -> Suggestions? {
        let typed = fold(word)
        guard typed.count >= 2, typed.allSatisfy(\.isLetter) else { return nil }
        let options = suggestedKeys(language).filter { $0.hasPrefix(typed) }.map { $0 + ":" }
        guard !options.isEmpty else { return nil }
        return Suggestions(replacing: word, options: options, completesKey: true)
    }

    // MARK: - Auxiliares

    private static let typeAliases: [String: String] = [
        "texto": "text", "textos": "text", "text": "text",
        "link": "link", "links": "link", "url": "link",
        "imagem": "image", "imagens": "image", "image": "image", "img": "image", "print": "image", "foto": "image",
        "arquivo": "file", "arquivos": "file", "file": "file",
        "sensivel": "sensitive", "sensiveis": "sensitive", "senha": "sensitive", "senhas": "sensitive",
        "sensitive": "sensitive",
        "texts": "text", "images": "image", "files": "file", "password": "sensitive", "passwords": "sensitive",
    ]

    /// Type names written in each interface language.
    private static let typeNames: [AppLanguage: [String: String]] = [
        .en: ["text": "text", "link": "link", "image": "image", "file": "file", "sensitive": "sensitive"],
        .ptBR: ["text": "texto", "link": "link", "image": "imagem", "file": "arquivo", "sensitive": "sensível"],
    ]

    /// Named dates, folded, in both languages → the canonical name.
    private static let dateAliases = [
        "today": "today", "hoje": "today",
        "yesterday": "yesterday", "ontem": "yesterday",
        "week": "week", "semana": "week",
        "month": "month", "mes": "month",
    ]

    /// Named dates written in each interface language.
    private static let dateNames: [AppLanguage: [String: String]] = [
        .en: ["today": "today", "yesterday": "yesterday", "week": "week", "month": "month"],
        .ptBR: ["today": "hoje", "yesterday": "ontem", "week": "semana", "month": "mês"],
    ]

    /// Divide em palavras, mantendo juntas as partes entre aspas (`app:"Google Chrome"`).
    static func tokenize(_ input: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inQuotes = false
        for character in input {
            if character == "\"" || character == "“" || character == "”" {
                inQuotes.toggle()
                current.append("\"")
            } else if character.isWhitespace && !inQuotes {
                if !current.isEmpty { tokens.append(current); current = "" }
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    /// "app:Slack" → ("app", "Slack"). Só para chaves conhecidas, para não
    /// confundir com "https://..." ou "10:30".
    private static func splitKey(_ token: String) -> (Key, String)? {
        guard let colon = token.firstIndex(of: ":"),
              let key = Key(alias: fold(String(token[..<colon]))) else { return nil }
        return (key, unquote(String(token[token.index(after: colon)...])))
    }

    private static func unquote(_ text: String) -> String {
        text.replacingOccurrences(of: "\"", with: "")
    }

    /// Minúsculas e sem acento ("Mês" → "mes").
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
    }

    private static func dateRange(for value: String, now: Date, calendar: Calendar) -> (start: Date, end: Date)? {
        let today = calendar.startOfDay(for: now)
        let day: TimeInterval = 24 * 60 * 60
        switch dateAliases[fold(value)] {
        case "today": return (today, today.addingTimeInterval(day))
        case "yesterday": return (today.addingTimeInterval(-day), today)
        case "week": return (today.addingTimeInterval(-6 * day), today.addingTimeInterval(day))
        case "month": return (today.addingTimeInterval(-29 * day), today.addingTimeInterval(day))
        default: break
        }

        // dd/mm, dd/mm/aaaa ou aaaa-mm-dd
        let numbers = value.split(whereSeparator: { $0 == "/" || $0 == "-" }).compactMap { Int($0) }
        var components = DateComponents()
        if value.contains("-"), numbers.count == 3 {
            (components.year, components.month, components.day) = (numbers[0], numbers[1], numbers[2])
        } else if value.contains("/"), numbers.count == 2 || numbers.count == 3 {
            components.day = numbers[0]
            components.month = numbers[1]
            var year = numbers.count == 3 ? numbers[2] : calendar.component(.year, from: now)
            if year < 100 { year += 2000 }
            components.year = year
        } else {
            return nil
        }
        guard let start = calendar.date(from: components),
              calendar.component(.day, from: start) == components.day else { return nil }
        return (start, start.addingTimeInterval(day))
    }
}
