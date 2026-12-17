import AppIntents
import AppKit

/// The most recent history items.
struct RecentClipsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Recent Prancheta Items"
    static let description = IntentDescription("Returns the latest copied items, newest first.",
                                               categoryName: "History")

    @Parameter(title: "Count", default: 5, inclusiveRange: (1, 50))
    var count: Int

    @Parameter(title: "Only of Type")
    var kind: ClipKindOption?

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$count) recent Prancheta items") {
            \.$kind
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[ClipItemEntity]> {
        .result(value: ClipItemStore.recent(limit: count, kind: kind?.clipKind))
    }
}

/// Search history using the same filters as the shelf.
struct SearchClipsIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Prancheta"
    static let description = IntentDescription(
        "Searches the history. Accepts the bar's filters: app:slack, type:image, date:today, \"exact phrase\".",
        categoryName: "History")

    @Parameter(title: "Search")
    var query: String

    @Parameter(title: "Limit", default: 10, inclusiveRange: (1, 100))
    var limit: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Search Prancheta for \(\.$query)") {
            \.$limit
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[ClipItemEntity]> {
        .result(value: ClipItemStore.search(query, limit: limit))
    }
}

/// Put a history item on the clipboard (without pasting).
struct CopyClipIntent: AppIntent {
    static let title: LocalizedStringResource = "Copy Prancheta Item"
    static let description = IntentDescription("Copies a history item to the clipboard.",
                                               categoryName: "History")

    @Parameter(title: "Item")
    var item: ClipItemEntity

    @Parameter(title: "Plain Text", default: false)
    var plainText: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Copy \(\.$item) from Prancheta") {
            \.$plainText
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let found = ClipItemStore.item(withID: item.id) else { throw ClipIntentError.notFound }
        PasteService.copy(found, plainText: plainText)
        try? Persistence.container.mainContext.save()
        SoundEffects.play()
        return .result()
    }
}

/// Save text to history without going through the clipboard.
struct SaveTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Save Text to Prancheta"
    static let description = IntentDescription(
        "Adds a text to the history without touching what is on the clipboard.",
        categoryName: "History")

    @Parameter(title: "Text")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$text) to Prancheta")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ClipItemEntity> {
        guard let item = PanelController.shared.createTextItem(text) else { throw ClipIntentError.emptyText }
        return .result(value: ClipItemEntity(item))
    }
}

/// Open the history shelf.
struct OpenShelfIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Prancheta History"
    static let description = IntentDescription("Opens the history bar, like the keyboard shortcut.",
                                               categoryName: "History")

    @MainActor
    func perform() async throws -> some IntentResult {
        PanelController.shared.show()
        return .result()
    }
}

/// Item types for filtering in Shortcuts.
enum ClipKindOption: String, AppEnum {
    case text, link, image, file

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Item Type"
    static let caseDisplayRepresentations: [ClipKindOption: DisplayRepresentation] = [
        .text: "Text", .link: "Link", .image: "Image", .file: "File",
    ]

    var clipKind: ClipKind {
        switch self {
        case .text: .text
        case .link: .link
        case .image: .image
        case .file: .file
        }
    }
}

/// Appears in Shortcuts, Spotlight and Siri without any setup.
struct PranchetaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenShelfIntent(),
                    phrases: ["Open the \(.applicationName) history", "Open \(.applicationName)"],
                    shortTitle: "Open History", systemImageName: "clipboard")
        AppShortcut(intent: RecentClipsIntent(),
                    phrases: ["Recent \(.applicationName) items"],
                    shortTitle: "Recent Items", systemImageName: "clock")
        AppShortcut(intent: SaveTextIntent(),
                    phrases: ["Save text to \(.applicationName)"],
                    shortTitle: "Save Text", systemImageName: "square.and.arrow.down")
    }
}
