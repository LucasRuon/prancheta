import SwiftUI
import UniformTypeIdentifiers

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, privacy, shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .privacy: String(localized: "Privacy")
        case .shortcuts: String(localized: "Shortcuts")
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .privacy: "hand.raised"
        case .shortcuts: "keyboard"
        }
    }
}

/// Janela de configurações: barra lateral com as seções e o conteúdo à direita.
struct SettingsView: View {
    @State private var pane: SettingsPane? = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $pane) { pane in
                Label(pane.title, systemImage: pane.icon)
                    .tag(pane)
            }
            .navigationSplitViewColumnWidth(190)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            let current = pane ?? .general
            VStack(alignment: .leading, spacing: 0) {
                Text(current.title)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                switch current {
                case .general: GeneralSettingsView()
                case .privacy: PrivacySettingsView()
                case .shortcuts: ShortcutSettingsView()
                }
            }
        }
        .frame(minWidth: 680, minHeight: 580)
    }
}

// MARK: - Geral

struct GeneralSettingsView: View {
    @AppStorage(SettingsKey.soundEffects) private var soundEffects = true
    @AppStorage(SettingsKey.pasteDestination) private var pasteDestination = PasteDestination.activeApp.rawValue
    @AppStorage(SettingsKey.alwaysPlainText) private var alwaysPlainText = false
    @AppStorage(SettingsKey.retention) private var retention = RetentionPeriod.year.rawValue
    @AppStorage(SettingsKey.imageRetention) private var imageRetention = ImageRetention.threeMonths.rawValue
    @AppStorage(SettingsKey.storageLimit) private var storageLimit = StorageLimit.gb1.rawValue
    @AppStorage(SettingsKey.imageQuality) private var imageQuality = ImageQuality.high.rawValue
    @AppStorage(SettingsKey.ocrEnabled) private var ocrEnabled = true
    @AppStorage(SettingsKey.cleanLinksOnCopy) private var cleanLinksOnCopy = false
    @AppStorage(SettingsKey.checkForUpdates) private var checkForUpdates = true

    @State private var openAtLogin = LoginItem.isEnabled
    @State private var includeSensitiveInBackup = false
    @State private var backupBusy = false
    @State private var importProgress: BackupService.ImportProgress?
    @State private var backupMessage: String?
    @State private var stats: (count: Int, bytes: Int64) = (0, 0)
    @State private var imageBytes = 0
    @State private var confirmingClear = false
    /// The language choice as stored in the app's own defaults domain.
    @State private var language = LanguageStore.app.read()
    @State private var offeringRelaunch = false

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: Binding(get: { language }, set: chooseLanguage)) {
                    ForEach(LanguageChoice.allCases) { choice in
                        Text(verbatim: choice.displayName).tag(choice)
                    }
                }
                Toggle("Open at Login", isOn: Binding(
                    get: { openAtLogin },
                    set: { LoginItem.setEnabled($0); openAtLogin = LoginItem.isEnabled }
                ))
                Toggle("Sound Effects", isOn: $soundEffects)
                DetailToggle(title: "Notify About New Versions",
                             detail: "Once a day, checks GitHub for a new version. Only that goes over the network; nothing from your history.",
                             isOn: $checkForUpdates)
                HStack {
                    Text("Version \(UpdateChecker.installedVersion?.description ?? "?")")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Check Now") { UpdateChecker.shared.checkAndReport() }
                }
            }

            Section("Paste Items") {
                ForEach(PasteDestination.allCases) { destination in
                    RadioRow(title: destination.title, detail: destination.detail,
                             isSelected: pasteDestination == destination.rawValue) {
                        pasteDestination = destination.rawValue
                    }
                }
                Toggle("Always Paste as Plain Text", isOn: $alwaysPlainText)
                    .toggleStyle(.checkbox)
            }

            Section("Keep History") {
                VStack(spacing: 4) {
                    Slider(value: Binding(get: { Double(retention) },
                                          set: { retention = Int($0.rounded()) }),
                           in: 0...Double(RetentionPeriod.allCases.count - 1), step: 1) {
                        EmptyView()
                    }
                    .labelsHidden()
                    HStack {
                        ForEach(RetentionPeriod.allCases, id: \.self) { period in
                            Text(period.label)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            if period != RetentionPeriod.allCases.last { Spacer() }
                        }
                    }
                }
                HStack {
                    Text("You have \(stats.count.formatted()) items (\(format(stats.bytes)))")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Erase History…") { confirmingClear = true }
                }
            }

            Section {
                HStack {
                    Button("Export History…", action: exportHistory)
                    Button("Import Backup…", action: importBackup)
                    Spacer()
                    if backupBusy, importProgress == nil { ProgressView().controlSize(.small) }
                }
                .disabled(backupBusy)
                if let importProgress {
                    VStack(alignment: .leading, spacing: 4) {
                        switch importProgress {
                        case .unpacking:
                            ProgressView().progressViewStyle(.linear)
                            Text("Unpacking the file…")
                        case .importing(let done, let total):
                            ProgressView(value: Double(done), total: Double(max(total, 1)))
                            Text("Importing \(done.formatted()) of \(total.formatted()) items · \(total == 0 ? 100 : done * 100 / total)%")
                                .monospacedDigit()
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Toggle("Include sensitive data in the backup", isOn: $includeSensitiveInBackup)
                    .toggleStyle(.checkbox)
                if let backupMessage {
                    Text(backupMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("The backup is a .zip file with your whole history, favorites and pinboards. Importing merges it with what is already here, without duplicates.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("Links") {
                DetailToggle(title: "Remove Trackers When Copying",
                             detail: "Strips utm_*, fbclid, gclid and the like, and unwraps Facebook, Instagram and Google links. Leave it off if you copy campaign links on purpose; “Paste Clean Link” stays in the right-click menu.",
                             isOn: $cleanLinksOnCopy)
            }

            Section("Search") {
                DetailToggle(title: "Recognize Text in Images",
                             detail: "Reads the text in screenshots and images so they show up in search. It all happens on your Mac.",
                             isOn: $ocrEnabled)
            }

            Section {
                Picker("Keep images", selection: $imageRetention) {
                    ForEach(ImageRetention.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Storage limit", selection: $storageLimit) {
                    ForEach(StorageLimit.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Image quality", selection: $imageQuality) {
                    ForEach(ImageQuality.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Text((ImageQuality(rawValue: imageQuality) ?? .high).detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Storage")
            } footer: {
                Text("Images take up \(format(Int64(imageBytes))). Past the limit, the oldest images go first; text takes little space and stays. Favorites and pinboards are never erased.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .onAppear(perform: refresh)
        .onChange(of: retention) { pruneAndRefresh() }
        .onChange(of: imageRetention) { pruneAndRefresh() }
        .onChange(of: storageLimit) { pruneAndRefresh() }
        .onChange(of: ocrEnabled) {
            if ocrEnabled { OCRService.shared.enqueuePending() }
        }
        .onChange(of: imageQuality) {
            // Recompacta o que já está guardado com a qualidade nova.
            ClipboardMonitor.shared.compactStoredImages()
            refresh()
        }
        .confirmationDialog("Erase the history?", isPresented: $confirmingClear) {
            Button("Erase History", role: .destructive) {
                ClipboardMonitor.shared.clearHistory()
                refresh()
            }
        } message: {
            Text("Favorites and items in pinboards stay.")
        }
        .alert("Relaunch Prancheta to change the language?", isPresented: $offeringRelaunch) {
            Button("Relaunch Now") { AppRelauncher.relaunch() }
            Button("Later", role: .cancel) {}
        } message: {
            Text("The new language is used the next time Prancheta opens.")
        }
    }

    /// Saves the choice as `AppleLanguages` in the app's domain; macOS applies it at the next launch.
    private func chooseLanguage(_ choice: LanguageChoice) {
        guard choice != language else { return }
        LanguageStore.app.write(choice)
        language = choice
        offeringRelaunch = true
    }

    private func refresh() {
        stats = ClipboardMonitor.shared.historyStats()
        imageBytes = ClipboardMonitor.shared.imageBytes()
        openAtLogin = LoginItem.isEnabled
    }

    private func exportHistory() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "Prancheta Backup \(Date.now.formatted(.iso8601.year().month().day())).zip"
        panel.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }

        backupBusy = true
        backupMessage = String(localized: "Exporting…")
        Task {
            do {
                let result = try await BackupService.export(to: url, includeSensitive: includeSensitiveInBackup)
                var message = String(localized: "Exported \(result.itemCount) items (\(format(result.bytes))) to “\(url.lastPathComponent)”.")
                if result.skippedSensitive > 0 {
                    message += " " + String(localized: "\(result.skippedSensitive) sensitive items were left out.")
                }
                backupMessage = message
            } catch {
                backupMessage = String(localized: "Export failed: \(error.localizedDescription)")
            }
            backupBusy = false
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.prompt = String(localized: "Import")
        guard panel.runModal() == .OK, let url = panel.url else { return }

        backupBusy = true
        backupMessage = nil
        importProgress = .unpacking
        Task {
            defer { importProgress = nil }
            do {
                let result = try await BackupService.importBackup(from: url) { importProgress = $0 }
                var message = String(localized: "Imported \(result.added) items.")
                if result.alreadyPresent > 0 {
                    message += " " + String(localized: "\(result.alreadyPresent) were already in the history.")
                }
                if result.outsideRetention > 0 {
                    message += " " + String(localized: "\(result.outsideRetention) were left out for being older than the “Keep History” period.")
                }
                if result.skippedSensitive > 0 {
                    message += " " + String(localized: "\(result.skippedSensitive) with sensitive data were not saved (Privacy → Sensitive Data).")
                }
                backupMessage = message
                refresh()
            } catch {
                backupMessage = String(localized: "Import failed: \(error.localizedDescription)")
            }
            backupBusy = false
        }
    }

    private func pruneAndRefresh() {
        ClipboardMonitor.shared.pruneHistory()
        refresh()
    }

    private func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

/// Linha com bolinha de seleção, título e explicação.
struct RadioRow: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isSelected ? "record.circle.fill" : "circle")
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                .font(.system(size: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

// MARK: - Privacidade

struct PrivacySettingsView: View {
    @AppStorage(SettingsKey.showDuringScreenSharing) private var showDuringScreenSharing = false
    @AppStorage(SettingsKey.linkPreviews) private var linkPreviews = true
    @AppStorage(SettingsKey.interactiveLinkPreview) private var interactiveLinkPreview: Bool?
    @AppStorage(SettingsKey.ignoreConfidential) private var ignoreConfidential = true
    @AppStorage(SettingsKey.ignoreTransient) private var ignoreTransient = true

    @AppStorage(SettingsKey.sensitiveDetection) private var sensitiveDetection = true
    @AppStorage(SettingsKey.sensitiveAction) private var sensitiveAction = SensitiveAction.expire.rawValue
    @AppStorage(SettingsKey.sensitiveExpiry) private var sensitiveExpiry = SensitiveExpiry.fiveMinutes.rawValue
    @AppStorage(SettingsKey.detectPasswords) private var detectPasswords = true
    @AppStorage(SettingsKey.detectTokens) private var detectTokens = true
    @AppStorage(SettingsKey.detectCards) private var detectCards = true
    @AppStorage(SettingsKey.detectDocuments) private var detectDocuments = true

    @State private var ignoredApps: [String] = []
    @State private var selectedApp: String?

    var interactivePreviewBinding: Binding<Bool> {
        Binding(get: { linkPreviews && interactiveLinkPreview == true },
                set: { if linkPreviews { interactiveLinkPreview = $0 } })
    }

    var body: some View {
        Form {
            Section {
                DetailToggle(title: "Show During Screen Sharing",
                             detail: "Let Prancheta appear to other people when you share your screen.",
                             isOn: $showDuringScreenSharing)
                DetailToggle(title: "Generate Link Previews",
                             detail: "Fetches a title and image for the cards. Links identified as local, sensitive or single-use are left out.",
                             isOn: $linkPreviews)
                DetailToggle(title: "Interactive Link Preview",
                             detail: "With Space, loads the full page. The site and third parties may get a visit when you open it or rest for half a second on another link. Videos play only with a click.",
                             isOn: interactivePreviewBinding)
                    .disabled(!linkPreviews)
            }

            Section {
                DetailToggle(title: "Ignore Confidential Content",
                             detail: "Don't save passwords and confidential data when detected.",
                             isOn: $ignoreConfidential)
                DetailToggle(title: "Ignore Transient Content",
                             detail: "Don't save temporary data generated by other apps.",
                             isOn: $ignoreTransient)
            }

            Section {
                DetailToggle(title: "Detect Sensitive Data",
                             detail: "Recognizes passwords, API keys, cards, CPF and CNPJ in what you copy, even when the source app doesn't mark them.",
                             isOn: $sensitiveDetection)
                if sensitiveDetection {
                    Picker("When detected", selection: $sensitiveAction) {
                        ForEach(SensitiveAction.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    if sensitiveAction == SensitiveAction.expire.rawValue {
                        Picker("Erase after", selection: $sensitiveExpiry) {
                            ForEach(SensitiveExpiry.allCases) { Text($0.label).tag($0.rawValue) }
                        }
                    }
                    LabeledContent("Look for") {
                        HStack(spacing: 12) {
                            Toggle("Passwords", isOn: $detectPasswords)
                            Toggle("Keys and tokens", isOn: $detectTokens)
                            Toggle("Cards", isOn: $detectCards)
                            Toggle("CPF and CNPJ", isOn: $detectDocuments)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            } header: {
                Text("Sensitive Data")
            } footer: {
                if sensitiveDetection {
                    Text("Sensitive items appear hidden (hover to see them). Favoriting or pinning to a pinboard keeps them from being erased. When an item is erased, the clipboard is cleared too if it still holds it.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(ignoredApps, id: \.self) { bundleID in
                    HStack(spacing: 8) {
                        if let icon = AppIconCache.icon(for: bundleID) {
                            Image(nsImage: icon).resizable().frame(width: 22, height: 22)
                        }
                        Text(AppInfo.name(for: bundleID))
                        Spacer()
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedApp = bundleID }
                    .listRowBackground(selectedApp == bundleID ? Color.accentColor.opacity(0.35) : nil)
                }
                HStack(spacing: 4) {
                    Button { addApps() } label: { Image(systemName: "plus") }
                    Button { removeSelectedApp() } label: { Image(systemName: "minus") }
                        .disabled(selectedApp == nil)
                    Spacer()
                }
                .buttonStyle(.borderless)
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ignore Apps")
                    Text("Don't save content copied from the apps below.")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { ignoredApps = AppSettings.ignoredApps }
    }

    private func addApps() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Ignore")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let bundleID = Bundle(url: url)?.bundleIdentifier, !ignoredApps.contains(bundleID) {
                ignoredApps.append(bundleID)
            }
        }
        AppSettings.ignoredApps = ignoredApps
    }

    private func removeSelectedApp() {
        guard let selectedApp else { return }
        ignoredApps.removeAll { $0 == selectedApp }
        self.selectedApp = nil
        AppSettings.ignoredApps = ignoredApps
    }
}

/// Interruptor com título e explicação embaixo.
struct DetailToggle: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
    }
}

// MARK: - Atalhos

struct ShortcutSettingsView: View {
    @AppStorage(SettingsKey.quickPasteModifier) private var quickPasteModifier = ModifierChoice.command.rawValue
    @AppStorage(SettingsKey.plainTextModifier) private var plainTextModifier = ModifierChoice.shift.rawValue

    @State private var confirmingReset = false
    /// Mudar esse número recria os gravadores (para mostrarem os atalhos padrão).
    @State private var resetToken = 0

    var body: some View {
        Form {
            Section {
                LabeledContent("Activate Prancheta") { ShortcutRecorder(action: .activate) }
                LabeledContent("Activate Stack") { ShortcutRecorder(action: .stack) }
            }

            Section {
                LabeledContent("Show Next Pinboard") { ShortcutRecorder(action: .nextBoard) }
                LabeledContent("Show Previous Pinboard") { ShortcutRecorder(action: .previousBoard) }
            }

            Section {
                Picker("Quick Paste", selection: $quickPasteModifier) {
                    ForEach([ModifierChoice.command, .option, .control]) { choice in
                        Text(verbatim: "\(choice.label) + 1…9").tag(choice.rawValue)
                    }
                }
                Picker("Plain Text Mode", selection: $plainTextModifier) {
                    ForEach([ModifierChoice.shift, .option, .control]) { choice in
                        Text(choice.label).tag(choice.rawValue)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Reset Shortcuts to Defaults…") { confirmingReset = true }
            }
            .listRowBackground(Color.clear)
        }
        .formStyle(.grouped)
        .id(resetToken)
        .confirmationDialog("Reset the shortcuts?", isPresented: $confirmingReset) {
            Button("Reset") {
                AppSettings.resetShortcuts()
                resetToken += 1
            }
        } message: {
            Text("All shortcuts go back to their defaults (⇧⌘V, ⇧⌘C, ⌘→, ⌘←, ⌘ + 1…9 and ⇧).")
        }
    }
}
