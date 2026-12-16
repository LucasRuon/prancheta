import SwiftUI
import UniformTypeIdentifiers

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, privacy, shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "Geral"
        case .privacy: "Privacidade"
        case .shortcuts: "Atalhos"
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

    var body: some View {
        Form {
            Section {
                Toggle("Abrir no Login", isOn: Binding(
                    get: { openAtLogin },
                    set: { LoginItem.setEnabled($0); openAtLogin = LoginItem.isEnabled }
                ))
                Toggle("Efeitos Sonoros", isOn: $soundEffects)
                DetailToggle(title: "Avisar sobre Versões Novas",
                             detail: "Uma vez por dia, olha no GitHub se saiu uma versão nova. Só isso vai pela rede; nada do seu histórico.",
                             isOn: $checkForUpdates)
                HStack {
                    Text("Versão \(UpdateChecker.installedVersion?.description ?? "?")")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Verificar Agora") { UpdateChecker.shared.checkAndReport() }
                }
            }

            Section("Colar Itens") {
                ForEach(PasteDestination.allCases) { destination in
                    RadioRow(title: destination.title, detail: destination.detail,
                             isSelected: pasteDestination == destination.rawValue) {
                        pasteDestination = destination.rawValue
                    }
                }
                Toggle("Sempre Colar como Texto Sem Formatação", isOn: $alwaysPlainText)
                    .toggleStyle(.checkbox)
            }

            Section("Manter Histórico") {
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
                    Text("Você tem \(stats.count.formatted()) itens (\(format(stats.bytes)))")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Apagar Histórico…") { confirmingClear = true }
                }
            }

            Section {
                HStack {
                    Button("Exportar Histórico…", action: exportHistory)
                    Button("Importar Backup…", action: importBackup)
                    Spacer()
                    if backupBusy, importProgress == nil { ProgressView().controlSize(.small) }
                }
                .disabled(backupBusy)
                if let importProgress {
                    VStack(alignment: .leading, spacing: 4) {
                        switch importProgress {
                        case .unpacking:
                            ProgressView().progressViewStyle(.linear)
                            Text("Descompactando o arquivo…")
                        case .importing(let done, let total):
                            ProgressView(value: Double(done), total: Double(max(total, 1)))
                            Text("Importando \(done.formatted()) de \(total.formatted()) itens · \(total == 0 ? 100 : done * 100 / total)%")
                                .monospacedDigit()
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Toggle("Incluir dados sensíveis no backup", isOn: $includeSensitiveInBackup)
                    .toggleStyle(.checkbox)
                if let backupMessage {
                    Text(backupMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("O backup é um arquivo .zip com todo o histórico, favoritos e pinboards. Importar junta com o que já existe, sem duplicar.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("Links") {
                DetailToggle(title: "Remover Rastreadores ao Copiar",
                             detail: "Tira utm_*, fbclid, gclid e similares, e desembrulha links do Facebook, Instagram e Google. Deixe desligado se você copia links de campanha de propósito; “Colar Link Limpo” continua no botão direito.",
                             isOn: $cleanLinksOnCopy)
            }

            Section("Busca") {
                DetailToggle(title: "Reconhecer Texto em Imagens",
                             detail: "Lê o texto dos prints e imagens para que apareçam na busca. Tudo acontece no seu Mac.",
                             isOn: $ocrEnabled)
            }

            Section {
                Picker("Manter imagens", selection: $imageRetention) {
                    ForEach(ImageRetention.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Limite de espaço", selection: $storageLimit) {
                    ForEach(StorageLimit.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Qualidade das imagens", selection: $imageQuality) {
                    ForEach(ImageQuality.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Text((ImageQuality(rawValue: imageQuality) ?? .high).detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Armazenamento")
            } footer: {
                Text("Imagens ocupam \(format(Int64(imageBytes))). Ao passar do limite, as imagens mais antigas saem primeiro; textos ocupam pouco e ficam. Favoritos e pinboards nunca são apagados.")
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
        .confirmationDialog("Apagar o histórico?", isPresented: $confirmingClear) {
            Button("Apagar Histórico", role: .destructive) {
                ClipboardMonitor.shared.clearHistory()
                refresh()
            }
        } message: {
            Text("Os favoritos e os itens em pinboards continuam.")
        }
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
        backupMessage = "Exportando…"
        Task {
            do {
                let result = try await BackupService.export(to: url, includeSensitive: includeSensitiveInBackup)
                var message = "Exportados \(result.itemCount) itens (\(format(result.bytes))) para “\(url.lastPathComponent)”."
                if result.skippedSensitive > 0 {
                    message += " \(result.skippedSensitive) itens sensíveis ficaram de fora."
                }
                backupMessage = message
            } catch {
                backupMessage = "Erro ao exportar: \(error.localizedDescription)"
            }
            backupBusy = false
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.prompt = "Importar"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        backupBusy = true
        backupMessage = nil
        importProgress = .unpacking
        Task {
            defer { importProgress = nil }
            do {
                let result = try await BackupService.importBackup(from: url) { importProgress = $0 }
                var message = "Importados \(result.added) itens."
                if result.alreadyPresent > 0 { message += " \(result.alreadyPresent) já estavam no histórico." }
                if result.outsideRetention > 0 {
                    message += " \(result.outsideRetention) ficaram de fora por serem mais antigos que o período de “Manter Histórico”."
                }
                if result.skippedSensitive > 0 {
                    message += " \(result.skippedSensitive) com dados sensíveis não foram guardados (Privacidade → Dados Sensíveis)."
                }
                backupMessage = message
                refresh()
            } catch {
                backupMessage = "Erro ao importar: \(error.localizedDescription)"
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
                DetailToggle(title: "Mostrar durante o compartilhamento de tela",
                             detail: "Permitir que a Prancheta apareça para outras pessoas quando você compartilhar sua tela.",
                             isOn: $showDuringScreenSharing)
                DetailToggle(title: "Gerar Visualizações de Links",
                             detail: "Busca título e imagem para os cards. Links identificados como locais, sensíveis ou de uso único ficam de fora.",
                             isOn: $linkPreviews)
                DetailToggle(title: "Prévia interativa de links",
                             detail: "Com Espaço, carrega a página completa. O site e terceiros podem receber uma visita ao abrir ou parar por meio segundo em outro link. Vídeos só tocam com um clique.",
                             isOn: interactivePreviewBinding)
                    .disabled(!linkPreviews)
            }

            Section {
                DetailToggle(title: "Ignorar Conteúdo Confidencial",
                             detail: "Não salve senhas e dados confidenciais quando detectados.",
                             isOn: $ignoreConfidential)
                DetailToggle(title: "Ignorar Conteúdo Transitório",
                             detail: "Não salve dados temporários gerados por outros aplicativos.",
                             isOn: $ignoreTransient)
            }

            Section {
                DetailToggle(title: "Detectar Dados Sensíveis",
                             detail: "Reconhece senhas, chaves de API, cartões, CPF e CNPJ no que você copia, mesmo sem marcação do app de origem.",
                             isOn: $sensitiveDetection)
                if sensitiveDetection {
                    Picker("Ao detectar", selection: $sensitiveAction) {
                        ForEach(SensitiveAction.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    if sensitiveAction == SensitiveAction.expire.rawValue {
                        Picker("Apagar depois de", selection: $sensitiveExpiry) {
                            ForEach(SensitiveExpiry.allCases) { Text($0.label).tag($0.rawValue) }
                        }
                    }
                    LabeledContent("Procurar") {
                        HStack(spacing: 12) {
                            Toggle("Senhas", isOn: $detectPasswords)
                            Toggle("Chaves e tokens", isOn: $detectTokens)
                            Toggle("Cartões", isOn: $detectCards)
                            Toggle("CPF e CNPJ", isOn: $detectDocuments)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            } header: {
                Text("Dados Sensíveis")
            } footer: {
                if sensitiveDetection {
                    Text("Itens sensíveis aparecem escondidos (passe o mouse para ver). Favoritar ou fixar num pinboard impede que se apaguem. Ao apagar, a área de transferência também é limpa se o item ainda estiver nela.")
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
                    Text("Ignorar Aplicativos")
                    Text("Não salve conteúdo copiado dos aplicativos abaixo.")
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
        panel.prompt = "Ignorar"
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
    let title: String
    let detail: String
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
                LabeledContent("Ativar Prancheta") { ShortcutRecorder(action: .activate) }
                LabeledContent("Ativar Pilha") { ShortcutRecorder(action: .stack) }
            }

            Section {
                LabeledContent("Mostrar Próximo Pinboard") { ShortcutRecorder(action: .nextBoard) }
                LabeledContent("Mostrar Pinboard Anterior") { ShortcutRecorder(action: .previousBoard) }
            }

            Section {
                Picker("Colagem Rápida", selection: $quickPasteModifier) {
                    ForEach([ModifierChoice.command, .option, .control]) { choice in
                        Text("\(choice.label) + 1…9").tag(choice.rawValue)
                    }
                }
                Picker("Modo de Texto Simples", selection: $plainTextModifier) {
                    ForEach([ModifierChoice.shift, .option, .control]) { choice in
                        Text(choice.label).tag(choice.rawValue)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Redefinir Atalhos para o Padrão…") { confirmingReset = true }
            }
            .listRowBackground(Color.clear)
        }
        .formStyle(.grouped)
        .id(resetToken)
        .confirmationDialog("Redefinir os atalhos?", isPresented: $confirmingReset) {
            Button("Redefinir") {
                AppSettings.resetShortcuts()
                resetToken += 1
            }
        } message: {
            Text("Todos os atalhos voltam ao padrão (⇧⌘V, ⇧⌘C, ⌘→, ⌘←, ⌘ + 1…9 e ⇧).")
        }
    }
}
