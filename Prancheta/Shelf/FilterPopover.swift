import SwiftUI

/// Filtros num popover, como no Paste: Tipo, App, Quadro e Data.
/// Cada botão liga ou desliga um trecho da busca (`tipo:imagem`, `app:Slack`...),
/// então o campo de busca e o popover sempre mostram o mesmo estado.
struct FilterPopover: View {
    @Bindable var state: ShelfState
    let pinboards: [Pinboard]

    @State private var showAllApps = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let visibleApps = 8

    /// Tokens are written in the interface language (`type:image` / `tipo:imagem`).
    private let types: [(title: String, symbol: String, token: String)] = [
        (String(localized: "Text"), "text.alignleft", SearchQuery.token(.type, "text", language: .current)),
        (String(localized: "Link"), "link", SearchQuery.token(.type, "link", language: .current)),
        (String(localized: "Image"), "photo", SearchQuery.token(.type, "image", language: .current)),
        (String(localized: "File"), "doc", SearchQuery.token(.type, "file", language: .current)),
        (String(localized: "Sensitive"), "lock.fill", SearchQuery.token(.type, "sensitive", language: .current)),
    ]

    private let dates: [(title: String, token: String)] = [
        (String(localized: "Today"), SearchQuery.token(.date, "today", language: .current)),
        (String(localized: "Yesterday"), SearchQuery.token(.date, "yesterday", language: .current)),
        (String(localized: "Last 7 Days"), SearchQuery.token(.date, "week", language: .current)),
        (String(localized: "Last 30 Days"), SearchQuery.token(.date, "month", language: .current)),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                section("Type") {
                    ForEach(types, id: \.token) { type in
                        chip(type.title, token: type.token) {
                            Image(systemName: type.symbol).font(.system(size: 11))
                        }
                    }
                }

                if !state.knownApps.isEmpty {
                    section("App") {
                        let apps = showAllApps ? state.knownApps : Array(state.knownApps.prefix(visibleApps))
                        ForEach(apps, id: \.self) { name in
                            chip(name, token: SearchQuery.token(.app, name, language: .current)) { appIcon(name) }
                        }
                        if !showAllApps, state.knownApps.count > visibleApps {
                            Button { showAllApps = true } label: {
                                FilterChip(title: String(localized: "More"), active: false) {
                                    Image(systemName: "chevron.down.circle").font(.system(size: 11))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !pinboards.isEmpty {
                    section("Pinboard") {
                        ForEach(pinboards) { pinboard in
                            chip(pinboard.name, token: SearchQuery.token(.board, pinboard.name, language: .current)) {
                                Circle().fill(Color(hex: pinboard.colorHex)).frame(width: 10, height: 10)
                            }
                        }
                    }
                }

                section("Date") {
                    ForEach(dates, id: \.token) { date in
                        chip(date.title, token: date.token) {
                            Image(systemName: "calendar").font(.system(size: 11))
                        }
                    }
                }
            }
            .padding(14)
        }
        .scrollIndicators(.automatic)
        .background(Color(white: 0.15).opacity(0.97), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12))
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8, content: content)
        }
    }

    private func chip<Icon: View>(_ title: String, token: String, @ViewBuilder icon: () -> Icon) -> some View {
        Button { state.toggleFilter(token) } label: {
            FilterChip(title: title, active: state.hasFilter(token), icon: icon)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func appIcon(_ name: String) -> some View {
        if let image = AppIconCache.icon(for: state.knownAppBundles[name]) {
            Image(nsImage: image).resizable().frame(width: 16, height: 16)
        } else {
            Image(systemName: "app").font(.system(size: 11))
        }
    }
}

private struct FilterChip<Icon: View>: View {
    let title: String
    let active: Bool
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 6) {
            icon.frame(width: 16, height: 16)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .frame(maxWidth: .infinity)
        .background(active ? Color.accentColor.opacity(0.85) : Color.white.opacity(0.09), in: Capsule())
        .foregroundStyle(active ? Color.white : Color.primary.opacity(0.85))
        .contentShape(Capsule())
    }
}
