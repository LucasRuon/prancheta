import SwiftUI

/// Esfera animada das sugestões inteligentes: um vidro roxo por dentro do qual
/// manchas de cor passeiam devagar, com um brilho que respira. Desenho próprio.
struct SmartOrb: View {
    var size: CGFloat = 40
    /// Mais devagar e sem brilho pulsante quando o Mac pede menos movimento.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let blobs: [(color: Color, speed: Double, phase: Double, radius: Double)] = [
        (Color(hex: "#FF6AD5"), 0.9, 0.0, 0.26),
        (Color(hex: "#4DD2FF"), 1.2, 2.1, 0.30),
        (Color(hex: "#FFB86B"), 0.7, 4.0, 0.22),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            orb(at: t)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func orb(at t: Double) -> some View {
        let breathe = 1 + 0.035 * sin(t * 1.7)
        return ZStack {
            Circle().fill(
                RadialGradient(colors: [Color(hex: "#7B5CFF"), Color(hex: "#2B1A7E")],
                               center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.85))

            ForEach(Array(blobs.enumerated()), id: \.offset) { _, blob in
                Circle()
                    .fill(blob.color.opacity(0.7))
                    .frame(width: size * 0.62, height: size * 0.62)
                    .offset(x: cos(t * blob.speed + blob.phase) * size * blob.radius,
                            y: sin(t * blob.speed * 1.3 + blob.phase) * size * blob.radius)
                    .blur(radius: size * 0.17)
                    .blendMode(.screen)
            }

            // Brilho de vidro no alto.
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.56, height: size * 0.3)
                .offset(x: -size * 0.08, y: -size * 0.3)
                .blur(radius: size * 0.04)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(.white.opacity(0.28), lineWidth: max(size * 0.02, 0.6)) }
        .shadow(color: Color(hex: "#8B6CFF").opacity(0.55), radius: size * 0.22)
        .scaleEffect(reduceMotion ? 1 : breathe)
    }
}

/// Tela que aparece na aba Sugestões até a pessoa liberar o acesso à tela.
struct SmartIntroView: View {
    let isEnabled: Bool
    let hasAccess: Bool
    let onAllow: () -> Void
    let onDisable: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            SmartOrb(size: 44)
                .padding(.bottom, 6)
            Text("Receba sugestões do que você está prestes a colar")
                .font(.system(size: 14, weight: .semibold))
            Text("As Sugestões leem a janela em que você vai colar, só quando você abre a Prancheta. O texto é reconhecido aqui no Mac e comparado com o seu histórico. Nada sai do computador e nada fica guardado.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            HStack(spacing: 10) {
                Button(hasAccess && !isEnabled ? "Ativar Sugestões" : "Permitir Acesso à Tela…", action: onAllow)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                Button("Desativar…", action: onDisable)
                    .disabled(!isEnabled)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
