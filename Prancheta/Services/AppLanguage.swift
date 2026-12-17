import Foundation

/// The interface language of the app: English (the source language) or
/// Brazilian Portuguese (a translation in the String Catalog).
///
/// Foundation only, with nothing from the app, so it can be tested on its own.
nonisolated enum AppLanguage: String, CaseIterable, Sendable {
    case en = "en"
    /// Brazilian Portuguese text, shipped as the `pt` localization so that every
    /// `pt-*` preference (pt-PT, pt-AO…) reaches it (AD-006).
    case ptBR = "pt"

    /// The localizations the app ships, in the order macOS sees them.
    static let localizations = allCases.map(\.rawValue)

    /// The language macOS picks for a preference list from the shipped
    /// localizations: the first English or Portuguese entry, else English.
    /// The app has no rule of its own, so it never disagrees with macOS.
    static func resolve(_ preferences: [String]) -> AppLanguage {
        Bundle.preferredLocalizations(from: localizations, forPreferences: preferences)
            .first.flatMap(AppLanguage.init(rawValue:)) ?? .en
    }

    /// The language macOS picked for this launch from the app's localizations
    /// (it only changes on the next launch).
    static let current = resolve(Bundle.main.preferredLocalizations)

    /// The locale used to format dates in this language.
    var locale: Locale {
        Locale(identifier: self == .ptBR ? "pt_BR" : "en_US")
    }

    /// Relative time, such as "3 minutes ago", in the resolved language.
    static func relativeDate(_ date: Date, now: Date = .now, language: AppLanguage) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language.locale
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    /// "pt-BR" → "pt", "en_GB" → "en".
    static func languageCode(of identifier: String) -> String {
        String(identifier.split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "").lowercased()
    }
}

/// The language control in Settings → General.
nonisolated enum LanguageChoice: String, CaseIterable, Identifiable, Sendable {
    case system, english, portuguese

    var id: String { rawValue }

    /// The English and Portuguese options always use their native names, as
    /// in the macOS language lists; only "System" is translated.
    var displayName: String {
        switch self {
        case .system: String(localized: "System", comment: "Language option: follow the macOS language")
        case .english: Self.endonym(of: "en")
        case .portuguese: Self.endonym(of: "pt")
        }
    }

    /// The `AppleLanguages` value this choice writes; `nil` removes the key.
    var appleLanguages: [String]? {
        switch self {
        case .system: nil
        case .english: [AppLanguage.en.rawValue]
        // What System Settings → Language & Region → Applications writes; macOS
        // resolves it to the `pt` localization.
        case .portuguese: ["pt-BR"]
        }
    }

    /// A language's name in that same language.
    private static func endonym(of code: String) -> String {
        let locale = Locale(identifier: code)
        let name = locale.localizedString(forLanguageCode: code) ?? code
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }
}

/// Reads and writes the language choice as `AppleLanguages` in the app's own
/// defaults domain: the same key that System Settings → Language & Region →
/// Applications writes, and that macOS reads when the app launches (door 4).
///
/// Reading looks only at the app's persistent domain, never at the global
/// macOS list (which `UserDefaults` lookups would fall back to).
nonisolated struct LanguageStore {
    static let key = "AppleLanguages"

    /// Where the choice is written (`.standard` writes to the app's domain).
    let defaults: UserDefaults
    /// The persistent domain that is read back (the app's bundle identifier).
    let domain: String

    /// The store of the running app.
    static var app: LanguageStore {
        LanguageStore(defaults: .standard, domain: Bundle.main.bundleIdentifier ?? "com.lucasruon.Prancheta")
    }

    func read() -> LanguageChoice {
        guard let list = defaults.persistentDomain(forName: domain)?[Self.key] as? [String],
              let first = list.first else { return .system }
        switch AppLanguage.languageCode(of: first) {
        case "en": return .english
        case "pt": return .portuguese
        default: return .system
        }
    }

    func write(_ choice: LanguageChoice) {
        if let languages = choice.appleLanguages {
            defaults.set(languages, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }
}
