import Foundation

func runAppLanguageTests() {
    section("App language")

    // C1: first English or Portuguese entry of the macOS list, else English,
    // decided by Bundle.preferredLocalizations over the shipped localizations
    // (AD-006: Portuguese ships as `pt`, so every `pt-*` reaches it).
    func resolved(_ preferences: [String]) -> String {
        AppLanguage.resolve(preferences) == .ptBR ? "pt-BR" : "en"
    }
    expect(resolved(["de-DE"]), "en", "lang: de-DE resolves to en")
    expect(resolved(["en-GB"]), "en", "lang: en-GB resolves to en")
    expect(resolved(["pt-PT"]), "pt-BR", "lang: pt-PT resolves to pt-BR")
    expect(resolved(["es-ES", "pt-BR"]), "pt-BR", "lang: es-ES,pt-BR resolves to pt-BR")
    expect(resolved(["fr-FR", "pt-PT"]), "pt-BR", "lang: fr-FR,pt-PT resolves to pt-BR")
    expect(resolved(["pt-PT", "en"]), "pt-BR", "lang: pt-PT,en resolves to pt-BR")
    expect(resolved(["en-US", "pt-BR"]), "en", "lang: en-US,pt-BR resolves to en")
    expect(resolved([]), "en", "lang: empty list resolves to en")
    expect(AppLanguage.localizations, ["en", "pt"], "lang: app localizations are en, pt")
    // The app has no rule of its own: it is what macOS picks from the shipped localizations.
    let examples = [["de-DE"], ["en-GB"], ["pt-PT"], ["es-ES", "pt-BR"], ["fr-FR", "pt-PT"],
                    ["pt-PT", "en"], ["en-US", "pt-BR"], ["pt-AO"], ["pt-BR"]]
    let macOS = examples.map { Bundle.preferredLocalizations(from: ["en", "pt"], forPreferences: $0).first ?? "" }
    expect(examples.map { AppLanguage.resolve($0).rawValue }, macOS, "lang: resolve agrees with macOS")

    // C10: relative date in the resolved language.
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let threeMinutesAgo = now.addingTimeInterval(-180)
    expect(AppLanguage.relativeDate(threeMinutesAgo, now: now, language: .en), "3 minutes ago",
           "relative time en: 3 minutes ago")
    expect(AppLanguage.relativeDate(threeMinutesAgo, now: now, language: .ptBR), "há 3 minutos",
           "relative time pt-BR: há 3 minutos")

    // C14: System plus the English and Portuguese options, the last two in their own language.
    expect(LanguageChoice.allCases, [.system, .english, .portuguese], "lang picker: 3 options in order")
    expect(LanguageChoice.english.displayName, "English", "lang picker: English is named English")
    expect(LanguageChoice.portuguese.displayName, "Português", "lang picker: Portuguese is Português")

    // C15, C17, C18, C19: the store over a throwaway defaults domain.
    let domain = "com.lucasruon.Prancheta.tests.language-\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: domain) else {
        expect(false, true, "lang store: throwaway domain opens")
        return
    }
    let store = LanguageStore(defaults: defaults, domain: domain)
    func stored() -> [String]? {
        defaults.persistentDomain(forName: domain)?[LanguageStore.key] as? [String]
    }
    func setDomain(_ languages: [String]?) {
        if let languages {
            defaults.setPersistentDomain([LanguageStore.key: languages], forName: domain)
        } else {
            defaults.removePersistentDomain(forName: domain)
        }
    }

    // No key → System, even though a plain lookup sees the global macOS list.
    setDomain(nil)
    expect(store.read(), .system, "lang store: no key reads System")
    let globalVisible = defaults.stringArray(forKey: LanguageStore.key)?.isEmpty == false
    expect(globalVisible && store.read() == .system, true, "lang store: ignores global AppleLanguages")

    setDomain(["en"])
    expect(store.read(), .english, "lang store: [en] reads English")
    setDomain(["pt-BR"])
    expect(store.read(), .portuguese, "lang store: [pt-BR] reads Português")
    setDomain(["fr"])
    expect(store.read(), .system, "lang store: [fr] reads System")

    setDomain(nil)
    store.write(.english)
    expect(stored() ?? [], ["en"], "lang store: English writes [en]")
    expect(store.read(), .english, "lang store: reads English back after write")
    store.write(.portuguese)
    expect(stored() ?? [], ["pt-BR"], "lang store: Portuguese writes [pt-BR]")
    expect(AppLanguage.resolve(stored() ?? []), .ptBR, "lang store: [pt-BR] resolves to Portuguese")
    expect(store.read(), .portuguese, "lang store: reads Portuguese back after write")
    store.write(.system)
    expect(stored() == nil, true, "lang store: System removes AppleLanguages")
    expect(store.read(), .system, "lang store: reads System back after removal")

    // Leave nothing behind.
    defaults.removePersistentDomain(forName: domain)
    let plist = URL.libraryDirectory.appending(path: "Preferences/\(domain).plist")
    try? FileManager.default.removeItem(at: plist)
}
