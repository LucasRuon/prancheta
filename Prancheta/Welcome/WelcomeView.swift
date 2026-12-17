import ApplicationServices
import SwiftUI

/// As três páginas da janela de boas-vindas.
struct WelcomeView: View {
    let controller: WelcomeWindowController

    @State private var page: Int
    private let pageCount = 3

    init(controller: WelcomeWindowController, initialPage: Int = 0) {
        self.controller = controller
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: IntroPage()
                case 1: SetupPage(controller: controller)
                default: TipsPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(page)

            footer
        }
        .frame(width: 620, height: 520)
        .background(alignment: .top) {
            // Luz laranja suave no topo, na cor do ícone, sobre o fundo da janela.
            ZStack(alignment: .top) {
                Color(nsColor: .windowBackgroundColor)
                LinearGradient(colors: [Color(red: 1, green: 0.55, blue: 0.15).opacity(0.22), .clear],
                               startPoint: .top, endPoint: .center)
            }
            .ignoresSafeArea()
        }
    }

    private var footer: some View {
        HStack {
            if page > 0 {
                Button("Back") { withAnimation(.easeInOut(duration: 0.25)) { page -= 1 } }
                    .controlSize(.large)
            }
            Spacer()
            HStack(spacing: 7) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Circle()
                        .fill(index == page ? Color.accentColor : Color.secondary.opacity(0.35))
                        .frame(width: 7, height: 7)
                }
            }
            Spacer()
            if page < pageCount - 1 {
                Button("Continue") { withAnimation(.easeInOut(duration: 0.25)) { page += 1 } }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            } else {
                Button("Get Started") { controller.finish() }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .frame(minHeight: 28)
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
        .padding(.top, 8)
    }
}

// MARK: - Página 1: o que é

private struct IntroPage: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                .padding(.top, 36)

            VStack(spacing: 6) {
                Text("Welcome to Prancheta")
                    .font(.system(size: 26, weight: .bold))
                Text("Everything you copy is saved, one shortcut away.")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 16) {
                FeatureRow(symbol: "clock.arrow.circlepath", color: .orange,
                           title: "History of everything you copy",
                           detail: "Text, links, images and files, with search even inside screenshots.")
                FeatureRow(symbol: "lock.shield.fill", color: .green,
                           title: "Private by default",
                           detail: "Everything stays on your Mac. Passwords and sensitive data appear hidden.")
                FeatureRow(symbol: "pin.fill", color: .blue,
                           title: "Organize your way",
                           detail: "Favorites and pinboards for what you use all the time.")
            }
            .padding(.top, 10)
            .frame(width: 440)

            Spacer(minLength: 0)
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let color: Color
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Página 2: configurar

private struct SetupPage: View {
    let controller: WelcomeWindowController

    @State private var hasPermission = AXIsProcessTrusted()
    @State private var openAtLogin = LoginItem.isEnabled

    private var shortcut: String {
        AppSettings.shortcut(for: .activate)?.display ?? String(localized: "the shortcut")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Set up in 1 minute")
                .font(.system(size: 24, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
                .padding(.bottom, 8)

            SetupStep(number: 1, isDone: controller.triedShortcut,
                      title: String(localized: "Open Prancheta with \(shortcut)"),
                      detail: controller.triedShortcut
                        ? String(localized: "It worked! The panel opens in any app. Esc closes it.")
                        : String(localized: "Try it now: press \(shortcut). It works in any app.")) {
                Keycaps(text: shortcut)
            }

            SetupStep(number: 2, isDone: hasPermission,
                      title: String(localized: "Allow direct pasting"),
                      detail: hasPermission
                        ? String(localized: "Permission granted. When you pick an item, it is pasted into the app you are in.")
                        : String(localized: "To paste into the app you are in, macOS asks for the Accessibility permission. Without it, the item is only copied.")) {
                if !hasPermission {
                    Button("Allow…") { PasteService.requestPermission() }
                }
            }

            SetupStep(number: 3, isDone: openAtLogin,
                      title: String(localized: "Open when your Mac starts"),
                      detail: String(localized: "That way your history keeps being saved.")) {
                Toggle(isOn: Binding(
                    get: { openAtLogin },
                    set: { LoginItem.setEnabled($0); openAtLogin = LoginItem.isEnabled }
                )) { EmptyView() }
                .toggleStyle(.switch)
                .labelsHidden()
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 44)
        // Confere a permissão a cada segundo: o ✓ aparece assim que ela é dada nos Ajustes.
        .task {
            while !Task.isCancelled {
                hasPermission = AXIsProcessTrusted()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct SetupStep<Accessory: View>: View {
    let number: Int
    let isDone: Bool
    let title: String
    let detail: String
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .fill(isDone ? Color.green : Color.secondary.opacity(0.18))
                    .frame(width: 30, height: 30)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Text(verbatim: "\(number)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
            .animation(.spring(duration: 0.3), value: isDone)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            accessory
        }
        .padding(14)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Página 3: dicas

private struct TipsPage: View {
    private var quick: String { AppSettings.quickPasteModifier.symbol }
    private var plain: String { AppSettings.plainTextModifier.symbol }
    private var stack: String { AppSettings.shortcut(for: .stack)?.display ?? "—" }

    var body: some View {
        VStack(spacing: 18) {
            Text("Quick tips")
                .font(.system(size: 24, weight: .bold))
                .padding(.top, 40)

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                tip("\(quick)1 … \(quick)9", "Pastes one of the first 9 items directly")
                tip(String(localized: "Space"), "Previews the selected item at a large size")
                tip("\(plain)↩", "Pastes without formatting (text only)")
                tip(stack, "Stack: copy several things and paste them one at a time with ⌘V")
                tip(String(localized: "app:  type:  date:"), "Search filters, like app:Slack or type:image")
                tip(String(localized: "Right-click"), "Pin to a pinboard, rename, edit, share")
            }
            .frame(width: 500)

            Text("You can change all of this in Settings (⌘,).")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.top, 6)

            Spacer(minLength: 0)
        }
    }

    private func tip(_ keys: String, _ text: LocalizedStringKey) -> some View {
        GridRow {
            Keycaps(text: keys)
                .gridColumnAlignment(.trailing)
            Text(text)
                .font(.system(size: 13))
        }
    }
}

/// Teclas desenhadas como teclas de teclado.
private struct Keycaps: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.15))
            }
            .fixedSize()
    }
}
