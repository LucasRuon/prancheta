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

    private let types: [(title: String, symbol: String, token: String)] = [
        ("Texto", "text.alignleft", "tipo:texto"),
        ("Link", "link", "tipo:link"),
        ("Imagem", "photo", "tipo:imagem"),
        ("Arquivo", "doc", "tipo:arquivo"),
        ("Sensível", "lock.fill", "tipo:sensível"),
    ]

    private let dates: [(title: String, token: String)] = [
        ("Hoje", "data:hoje"),
        ("Ontem", "data:ontem"),
        ("Últimos 7 dias", "data:semana"),
        ("Últimos 30 dias", "data:mês"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                section("Tipo") {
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
                            chip(name, token: "app:" + quoted(name)) { appIcon(name) }
                        }
                        if !showAllApps, state.knownApps.count > visibleApps {
                            Button { showAllApps = true } label: {
                                FilterChip(title: "Mais", active: false) {
                                    Image(systemName: "chevron.down.circle").font(.system(size: 11))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !pinboards.isEmpty {
                    section("Quadro") {
                        ForEach(pinboards) { pinboard in
                            chip(pinboard.name, token: "quadro:" + quoted(pinboard.name)) {
                                Circle().fill(Color(hex: pinboard.colorHex)).frame(width: 10, height: 10)
                            }
                        }
                    }
                }

                section("Data") {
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

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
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

    /// Nomes com espaço vão entre aspas, como a busca espera.
    private func quoted(_ value: String) -> String {
        value.contains(" ") ? "\"\(value)\"" : value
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
