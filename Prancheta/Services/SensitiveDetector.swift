import Foundation

/// Sensitive data types recognized by Prancheta.
nonisolated enum SensitiveKind: String, CaseIterable, Sendable {
    case password, apiKey, card, cpf, cnpj

    var label: String {
        switch self {
        case .password: String(localized: "Password")
        case .apiKey: String(localized: "Key or token")
        case .card: String(localized: "Card")
        case .cpf: "CPF"
        case .cnpj: "CNPJ"
        }
    }
}

/// Which categories to look for (Settings → Privacy → Sensitive Data).
nonisolated struct SensitiveCategories: Sendable {
    var passwords = true
    var tokens = true
    var cards = true
    var documents = true

    static let all = SensitiveCategories()
}

/// Recognize passwords, API keys, cards, CPF and CNPJ in copied text.
///
/// Foundation only, with nothing from the app: testable in isolation.
nonisolated enum SensitiveDetector {
    static func detect(_ text: String, categories: SensitiveCategories = .all) -> SensitiveKind? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Known keys count even in the middle of a longer text.
        if categories.tokens, containsKnownSecret(trimmed) { return .apiKey }

        // The rest only counts when the entire item is the data (a long text
        // mentioning a CPF should not be hidden in full).
        guard trimmed.count <= 256 else { return nil }
        if categories.documents, isCPF(trimmed) { return .cpf }
        if categories.documents, isCNPJ(trimmed) { return .cnpj }
        if categories.cards, isCardNumber(trimmed) { return .card }
        if categories.tokens, isGenericToken(trimmed) { return .apiKey }
        if categories.passwords, looksLikePassword(trimmed) { return .password }
        return nil
    }

    /// Masked version for display on the card, keeping the ending when it helps
    /// recognition ("•••• 1234", "•••.•••.•••-01").
    static func masked(_ text: String, kind: SensitiveKind) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.filter(\.isNumber)
        switch kind {
        case .password:
            return String(repeating: "•", count: min(max(trimmed.count, 8), 16))
        case .apiKey:
            if trimmed.count > 64 || trimmed.contains(where: \.isWhitespace) {
                return String(localized: "Text with a key or token")
            }
            return String(trimmed.prefix(4)) + String(repeating: "•", count: 12)
        case .card:
            return "•••• •••• •••• " + String(digits.suffix(4))
        case .cpf:
            return "•••.•••.•••-" + String(digits.suffix(2))
        case .cnpj:
            return "••.•••.•••/••••-" + String(trimmed.suffix(2))
        }
    }

    // MARK: - Keys and tokens

    private static let secretPatterns: [NSRegularExpression] = [
        #"-----BEGIN [A-Z ]*PRIVATE KEY-----"#,                     // private key
        #"\bsk-(?:proj-|ant-[a-z0-9]+-)?[A-Za-z0-9_\-]{20,}"#,     // OpenAI, Anthropic
        #"\b[spr]k_(?:live|test)_[A-Za-z0-9]{16,}"#,               // Stripe
        #"\bgh[pousr]_[A-Za-z0-9]{30,}"#,                          // GitHub
        #"\bgithub_pat_[A-Za-z0-9_]{40,}"#,                        // GitHub
        #"\bglpat-[A-Za-z0-9_\-]{20,}"#,                           // GitLab
        #"\bxox[abposr]-[A-Za-z0-9\-]{10,}"#,                      // Slack
        #"\bAKIA[0-9A-Z]{16}\b"#,                                  // AWS
        #"\bAIza[0-9A-Za-z_\-]{35}"#,                              // Google
        #"\bya29\.[0-9A-Za-z_\-]{20,}"#,                           // Google OAuth
        #"\bEAA[A-Za-z0-9]{80,}"#,                                 // Meta (Facebook/Instagram)
        #"\bnpm_[A-Za-z0-9]{36}\b"#,                               // npm
        #"\bhf_[A-Za-z0-9]{30,}"#,                                 // Hugging Face
        #"\beyJ[A-Za-z0-9_\-]{10,}\.eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}"#, // JWT
        #"(?i)\bbearer\s+[A-Za-z0-9_\-\.=]{20,}"#,                 // Authorization header
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    static func containsKnownSecret(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return secretPatterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }

    /// Long random sequence (uppercase, lowercase and numbers), typical of
    /// tokens. Git hashes and UUIDs (only lowercase and numbers) are excluded.
    static func isGenericToken(_ text: String) -> Bool {
        guard text.count >= 32, !text.contains("://"), !text.hasPrefix("/") else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-.=+/"))
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) && $0.isASCII }) else { return false }
        return text.contains(where: \.isUppercase) && text.contains(where: \.isLowercase)
            && text.contains(where: \.isNumber)
    }

    // MARK: - Passwords

    /// Punctuation common in file names, domains and code: does not count as a "password symbol".
    private static let neutralSymbols: Set<Character> = [".", "-", "_", "/"]

    /// A single word, 8 to 64 characters, with at least 3 types among
    /// uppercase, lowercase, numbers and symbols, and at least 3 letters.
    static func looksLikePassword(_ text: String) -> Bool {
        guard (8...64).contains(text.count),
              !text.contains(where: \.isWhitespace),
              !text.contains("://"), !text.hasPrefix("/"), !text.hasPrefix("~"),
              !isEmail(text)
        else { return false }

        let letters = text.filter(\.isLetter).count
        guard letters >= 3 else { return false }

        let hasLower = text.contains(where: \.isLowercase)
        let hasUpper = text.contains(where: \.isUppercase)
        let hasDigit = text.contains(where: \.isNumber)
        let hasSymbol = text.contains { !$0.isLetter && !$0.isNumber && !neutralSymbols.contains($0) }
        return [hasLower, hasUpper, hasDigit, hasSymbol].filter { $0 }.count >= 3
    }

    private static func isEmail(_ text: String) -> Bool {
        text.range(of: #"^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}\.?$"#, options: .regularExpression) != nil
    }

    // MARK: - Documents

    /// Only digits and usual punctuation (". - /" and space).
    private static func onlyDocumentCharacters(_ text: String, allowLetters: Bool = false) -> Bool {
        text.allSatisfy { $0.isNumber || ".-/ ".contains($0) || (allowLetters && $0.isASCII && $0.isLetter) }
    }

    static func isCPF(_ text: String) -> Bool {
        guard onlyDocumentCharacters(text) else { return false }
        let digits = text.compactMap(\.wholeNumberValue)
        guard digits.count == 11, Set(digits).count > 1 else { return false }

        func checkDigit(_ slice: ArraySlice<Int>, startWeight: Int) -> Int {
            let sum = zip(slice, stride(from: startWeight, to: 1, by: -1)).reduce(0) { $0 + $1.0 * $1.1 }
            let rest = (sum * 10) % 11
            return rest == 10 ? 0 : rest
        }
        return checkDigit(digits[0..<9], startWeight: 10) == digits[9]
            && checkDigit(digits[0..<10], startWeight: 11) == digits[10]
    }

    /// Numeric and alphanumeric CNPJ (in effect since July 2026): 12
    /// characters from 0–9/A–Z plus 2 check digits. Each character's value is
    /// its ASCII code minus 48, preserving the old calculation for numbers.
    static func isCNPJ(_ text: String) -> Bool {
        guard onlyDocumentCharacters(text.uppercased(), allowLetters: true) else { return false }
        let characters = text.uppercased().filter { $0.isNumber || ($0.isASCII && $0.isLetter) }
        guard characters.count == 14 else { return false }

        let values = characters.map { Int($0.asciiValue ?? 0) - 48 }
        let checkDigits = values.suffix(2)
        guard checkDigits.allSatisfy({ (0...9).contains($0) }), Set(values).count > 1 else { return false }

        func checkDigit(_ slice: ArraySlice<Int>) -> Int {
            let weights = slice.count == 12 ? [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
                                            : [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
            let sum = zip(slice, weights).reduce(0) { $0 + $1.0 * $1.1 }
            let rest = sum % 11
            return rest < 2 ? 0 : 11 - rest
        }
        return checkDigit(values[0..<12]) == values[12] && checkDigit(values[0..<13]) == values[13]
    }

    /// 13 to 19 digits (with spaces or dashes), a known card network and a
    /// valid Luhn check digit.
    static func isCardNumber(_ text: String) -> Bool {
        guard text.allSatisfy({ $0.isNumber || $0 == " " || $0 == "-" }) else { return false }
        let digits = text.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count), let first = digits.first, (3...6).contains(first) else { return false }

        let sum = digits.reversed().enumerated().reduce(0) { total, pair in
            let (index, digit) = pair
            guard index % 2 == 1 else { return total + digit }
            let doubled = digit * 2
            return total + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum % 10 == 0
    }
}
