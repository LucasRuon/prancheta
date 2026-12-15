import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Opções

enum PasteDestination: String, CaseIterable, Identifiable {
    case activeApp, clipboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .activeApp: "Para Aplicativo Ativo"
        case .clipboard: "Para a Área de Transferência"
        }
    }

    var detail: String {
        switch self {
        case .activeApp: "Cole os itens selecionados diretamente no aplicativo que você está usando no momento."
        case .clipboard: "Copie os itens selecionados para a área de transferência do sistema para que você possa colá-los manualmente mais tarde."
        }
    }
}

enum RetentionPeriod: Int, CaseIterable {
    case day, week, month, year, forever

    var label: String {
        switch self {
        case .day: "Dia"
        case .week: "Semana"
        case .month: "Mês"
        case .year: "Ano"
        case .forever: "Para Sempre"
        }
    }

    /// Por quanto tempo guardar; `nil` = para sempre.
    var interval: TimeInterval? {
        let day: TimeInterval = 24 * 60 * 60
        switch self {
        case .day: return day
        case .week: return 7 * day
        case .month: return 30 * day
        case .year: return 365 * day
        case .forever: return nil
        }
    }
}

/// Por quanto tempo guardar imagens (pode ser menos que o resto do histórico).
enum ImageRetention: Int, CaseIterable, Identifiable {
    case sameAsHistory, week, month, threeMonths, year

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .sameAsHistory: "Igual ao histórico"
        case .week: "1 semana"
        case .month: "1 mês"
        case .threeMonths: "3 meses"
        case .year: "1 ano"
        }
    }

    var interval: TimeInterval? {
        let day: TimeInterval = 24 * 60 * 60
        switch self {
        case .sameAsHistory: return nil
        case .week: return 7 * day
        case .month: return 30 * day
        case .threeMonths: return 90 * day
        case .year: return 365 * day
        }
    }
}

/// Teto de espaço para imagens e anexos. Passou dele, saem as imagens mais antigas.
enum StorageLimit: Int, CaseIterable, Identifiable {
    case mb250, mb500, gb1, gb2, gb5, unlimited

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .mb250: "250 MB"
        case .mb500: "500 MB"
        case .gb1: "1 GB"
        case .gb2: "2 GB"
        case .gb5: "5 GB"
        case .unlimited: "Sem limite"
        }
    }

    var bytes: Int? {
        let mb = 1024 * 1024
        switch self {
        case .mb250: return 250 * mb
        case .mb500: return 500 * mb
        case .gb1: return 1024 * mb
        case .gb2: return 2048 * mb
        case .gb5: return 5120 * mb
        case .unlimited: return nil
        }
    }
}

enum ImageQuality: String, CaseIterable, Identifiable {
    case original, high, economy

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: "Original (PNG)"
        case .high: "Alta (HEIC)"
        case .economy: "Econômica (HEIC até 2000 px)"
        }
    }

    var detail: String {
        switch self {
        case .original: "Guarda a imagem como veio. Ocupa mais espaço."
        case .high: "Mesma resolução, uns 80% menor. Diferença imperceptível em prints."
        case .economy: "Reduz imagens grandes para 2000 px no lado maior. Uns 90% menor."
        }
    }

    /// Lado maior máximo em pixels; `nil` = não reduz.
    var maxPixels: Int? { self == .economy ? 2000 : nil }
    var compression: Double { self == .economy ? 0.75 : 0.8 }
}

/// O que fazer quando um dado sensível é copiado.
enum SensitiveAction: String, CaseIterable, Identifiable {
    case mask, expire, skip

    var id: String { rawValue }

    var label: String {
        switch self {
        case .mask: "Esconder no card"
        case .expire: "Esconder e apagar depois"
        case .skip: "Não salvar"
        }
    }
}

enum SensitiveExpiry: Int, CaseIterable, Identifiable {
    case oneMinute = 60, fiveMinutes = 300, fifteenMinutes = 900, oneHour = 3600

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .oneMinute: "1 minuto"
        case .fiveMinutes: "5 minutos"
        case .fifteenMinutes: "15 minutos"
        case .oneHour: "1 hora"
        }
    }
}

enum ModifierChoice: String, CaseIterable, Identifiable {
    case command, option, control, shift

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .command: "⌘"
        case .option: "⌥"
        case .control: "⌃"
        case .shift: "⇧"
        }
    }

    var label: String {
        switch self {
        case .command: "⌘ Command"
        case .option: "⌥ Option"
        case .control: "⌃ Control"
        case .shift: "⇧ Shift"
        }
    }

    var flag: NSEvent.ModifierFlags {
        switch self {
        case .command: .command
        case .option: .option
        case .control: .control
        case .shift: .shift
        }
    }

    var eventModifiers: SwiftUI.EventModifiers {
        switch self {
        case .command: .command
        case .option: .option
        case .control: .control
        case .shift: .shift
        }
    }
}

// MARK: - Atalhos

/// Um atalho de teclado gravado pelo usuário (tecla + modificadores).
nonisolated struct Shortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifierFlags: UInt
    var keyLabel: String

    static let relevantFlags: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, keyLabel: String) {
        self.keyCode = keyCode
        self.modifierFlags = modifiers.intersection(Self.relevantFlags).rawValue
        self.keyLabel = keyLabel
    }

    var modifiers: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifierFlags) }

    /// "⇧⌘V", na ordem padrão do macOS.
    var display: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + keyLabel
    }

    /// Os modificadores no formato da API Carbon (usada no atalho global).
    var carbonModifiers: Int {
        var result = 0
        if modifiers.contains(.command) { result |= cmdKey }
        if modifiers.contains(.option) { result |= optionKey }
        if modifiers.contains(.control) { result |= controlKey }
        if modifiers.contains(.shift) { result |= shiftKey }
        return result
    }

    func matches(_ event: NSEvent) -> Bool {
        event.keyCode == keyCode
            && event.modifierFlags.intersection(Self.relevantFlags).rawValue == modifierFlags
    }

    static func label(keyCode: UInt16, characters: String?) -> String {
        switch Int(keyCode) {
        case kVK_LeftArrow: "←"
        case kVK_RightArrow: "→"
        case kVK_UpArrow: "↑"
        case kVK_DownArrow: "↓"
        case kVK_Space: "Espaço"
        case kVK_Return: "↩"
        case kVK_Tab: "⇥"
        case kVK_Delete: "⌫"
        case kVK_ForwardDelete: "⌦"
        case kVK_Escape: "⎋"
        case kVK_F1: "F1"
        case kVK_F2: "F2"
        case kVK_F3: "F3"
        case kVK_F4: "F4"
        case kVK_F5: "F5"
        case kVK_F6: "F6"
        case kVK_F7: "F7"
        case kVK_F8: "F8"
        case kVK_F9: "F9"
        case kVK_F10: "F10"
        case kVK_F11: "F11"
        case kVK_F12: "F12"
        default: (characters ?? "?").uppercased()
        }
    }
}

enum ShortcutAction: String, CaseIterable {
    case activate, stack, nextBoard, previousBoard

    var storageKey: String { "shortcut." + rawValue }

    var defaultShortcut: Shortcut {
        switch self {
        case .activate: Shortcut(keyCode: UInt16(kVK_ANSI_V), modifiers: [.command, .shift], keyLabel: "V")
        case .stack: Shortcut(keyCode: UInt16(kVK_ANSI_C), modifiers: [.command, .shift], keyLabel: "C")
        case .nextBoard: Shortcut(keyCode: UInt16(kVK_RightArrow), modifiers: .command, keyLabel: "→")
        case .previousBoard: Shortcut(keyCode: UInt16(kVK_LeftArrow), modifiers: .command, keyLabel: "←")
        }
    }
}

// MARK: - Chaves e leitura

/// Nomes das configurações no UserDefaults. As telas usam `@AppStorage`
/// com esses nomes; o resto do app lê pelo `AppSettings`.
enum SettingsKey {
    static let pasteDestination = "pasteDestination"
    static let alwaysPlainText = "alwaysPlainText"
    static let soundEffects = "soundEffects"
    static let retention = "retention"
    static let showDuringScreenSharing = "showDuringScreenSharing"
    static let linkPreviews = "linkPreviews"
    static let ignoreConfidential = "ignoreConfidential"
    static let ignoreTransient = "ignoreTransient"
    static let ignoredApps = "ignoredApps"
    static let quickPasteModifier = "quickPasteModifier"
    static let plainTextModifier = "plainTextModifier"
    static let imageRetention = "imageRetention"
    static let storageLimit = "storageLimit"
    static let imageQuality = "imageQuality"
    static let storageMigrationDone = "storageMigrationV1Done"
    static let sensitiveDetection = "sensitiveDetection"
    static let sensitiveAction = "sensitiveAction"
    static let sensitiveExpiry = "sensitiveExpiry"
    static let detectPasswords = "detectPasswords"
    static let detectTokens = "detectTokens"
    static let detectCards = "detectCards"
    static let detectDocuments = "detectDocuments"
    static let sensitiveMigrationDone = "sensitiveMigrationV1Done"
    static let ocrEnabled = "ocrEnabled"
    static let cleanLinksOnCopy = "cleanLinksOnCopy"
    static let smartSuggestions = "smartSuggestions"
    static let checkForUpdates = "checkForUpdates"
}

enum AppSettings {
    private static var store: UserDefaults { .standard }

    /// Acesso às Chaves e Senhas vêm ignorados de fábrica.
    static let defaultIgnoredApps = ["com.apple.keychainaccess", "com.apple.Passwords"]

    /// Valores de fábrica, usados enquanto o usuário não muda nada.
    static func registerDefaults() {
        store.register(defaults: [
            SettingsKey.pasteDestination: PasteDestination.activeApp.rawValue,
            SettingsKey.alwaysPlainText: false,
            SettingsKey.soundEffects: true,
            SettingsKey.retention: RetentionPeriod.year.rawValue,
            // Em chamadas com tela compartilhada, o histórico não aparece para os outros.
            SettingsKey.showDuringScreenSharing: false,
            SettingsKey.linkPreviews: true,
            SettingsKey.ignoreConfidential: true,
            SettingsKey.ignoreTransient: true,
            SettingsKey.ignoredApps: defaultIgnoredApps.joined(separator: "\n"),
            SettingsKey.quickPasteModifier: ModifierChoice.command.rawValue,
            SettingsKey.plainTextModifier: ModifierChoice.shift.rawValue,
            SettingsKey.imageRetention: ImageRetention.threeMonths.rawValue,
            SettingsKey.storageLimit: StorageLimit.gb1.rawValue,
            SettingsKey.imageQuality: ImageQuality.high.rawValue,
            SettingsKey.sensitiveDetection: true,
            // Sensível só fica guardado por alguns minutos (o banco não é criptografado).
            SettingsKey.sensitiveAction: SensitiveAction.expire.rawValue,
            SettingsKey.sensitiveExpiry: SensitiveExpiry.fiveMinutes.rawValue,
            SettingsKey.detectPasswords: true,
            SettingsKey.detectTokens: true,
            SettingsKey.detectCards: true,
            SettingsKey.detectDocuments: true,
            SettingsKey.ocrEnabled: true,
            SettingsKey.cleanLinksOnCopy: false,
            SettingsKey.smartSuggestions: false,
            SettingsKey.checkForUpdates: true,
        ])
    }

    static var pasteDestination: PasteDestination {
        PasteDestination(rawValue: store.string(forKey: SettingsKey.pasteDestination) ?? "") ?? .activeApp
    }

    static var alwaysPlainText: Bool { store.bool(forKey: SettingsKey.alwaysPlainText) }
    static var soundEffects: Bool { store.bool(forKey: SettingsKey.soundEffects) }
    static var showDuringScreenSharing: Bool { store.bool(forKey: SettingsKey.showDuringScreenSharing) }
    static var linkPreviews: Bool { store.bool(forKey: SettingsKey.linkPreviews) }
    static var ignoreConfidential: Bool { store.bool(forKey: SettingsKey.ignoreConfidential) }
    static var ignoreTransient: Bool { store.bool(forKey: SettingsKey.ignoreTransient) }

    static var retention: RetentionPeriod {
        RetentionPeriod(rawValue: store.integer(forKey: SettingsKey.retention)) ?? .year
    }

    static var imageRetention: ImageRetention {
        ImageRetention(rawValue: store.integer(forKey: SettingsKey.imageRetention)) ?? .threeMonths
    }

    static var storageLimit: StorageLimit {
        StorageLimit(rawValue: store.integer(forKey: SettingsKey.storageLimit)) ?? .gb1
    }

    static var imageQuality: ImageQuality {
        ImageQuality(rawValue: store.string(forKey: SettingsKey.imageQuality) ?? "") ?? .high
    }

    static var ocrEnabled: Bool { store.bool(forKey: SettingsKey.ocrEnabled) }
    static var smartSuggestions: Bool { store.bool(forKey: SettingsKey.smartSuggestions) }
    static var checkForUpdates: Bool { store.bool(forKey: SettingsKey.checkForUpdates) }
    static var cleanLinksOnCopy: Bool { store.bool(forKey: SettingsKey.cleanLinksOnCopy) }

    static var sensitiveDetection: Bool { store.bool(forKey: SettingsKey.sensitiveDetection) }

    static var sensitiveAction: SensitiveAction {
        SensitiveAction(rawValue: store.string(forKey: SettingsKey.sensitiveAction) ?? "") ?? .expire
    }

    static var sensitiveExpiry: TimeInterval {
        TimeInterval(SensitiveExpiry(rawValue: store.integer(forKey: SettingsKey.sensitiveExpiry))?.rawValue ?? 300)
    }

    static var sensitiveCategories: SensitiveCategories {
        SensitiveCategories(passwords: store.bool(forKey: SettingsKey.detectPasswords),
                            tokens: store.bool(forKey: SettingsKey.detectTokens),
                            cards: store.bool(forKey: SettingsKey.detectCards),
                            documents: store.bool(forKey: SettingsKey.detectDocuments))
    }

    static var quickPasteModifier: ModifierChoice {
        ModifierChoice(rawValue: store.string(forKey: SettingsKey.quickPasteModifier) ?? "") ?? .command
    }

    static var plainTextModifier: ModifierChoice {
        ModifierChoice(rawValue: store.string(forKey: SettingsKey.plainTextModifier) ?? "") ?? .shift
    }

    /// Bundle IDs dos apps cujas cópias não são guardadas.
    static var ignoredApps: [String] {
        get {
            (store.string(forKey: SettingsKey.ignoredApps) ?? "")
                .split(separator: "\n").map(String.init)
        }
        set {
            store.set(newValue.joined(separator: "\n"), forKey: SettingsKey.ignoredApps)
        }
    }

    /// O atalho gravado; `nil` se o usuário apagou.
    static func shortcut(for action: ShortcutAction) -> Shortcut? {
        guard let data = store.data(forKey: action.storageKey) else { return action.defaultShortcut }
        return try? JSONDecoder().decode(Shortcut.self, from: data) // dado vazio = atalho apagado
    }

    static func setShortcut(_ shortcut: Shortcut?, for action: ShortcutAction) {
        let data = shortcut.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        store.set(data, forKey: action.storageKey)
        HotKeyCenter.shared.reload()
    }

    static func resetShortcuts() {
        for action in ShortcutAction.allCases {
            store.removeObject(forKey: action.storageKey)
        }
        store.removeObject(forKey: SettingsKey.quickPasteModifier)
        store.removeObject(forKey: SettingsKey.plainTextModifier)
        HotKeyCenter.shared.reload()
    }
}
