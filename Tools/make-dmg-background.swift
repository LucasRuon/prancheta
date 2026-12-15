// Desenha o fundo da janela do .dmg: seta do app para Aplicativos e a dica de "Substituir".
// Uso: swift Tools/make-dmg-background.swift <pasta de saída>
// Gera bg.png (660×440) e bg@2x.png (1320×880); o gerar-dmg.sh junta os dois num .tiff.
import AppKit

let width: CGFloat = 660, height: CGFloat = 440
let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func render(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height) // pontos; os pixels vêm da escala
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // As medidas abaixo contam de cima para baixo, como no Finder; `top(_:)` converte.
    func top(_ y: CGFloat) -> CGFloat { height - y }

    // Fundo claro com um toque laranja no topo (a cor do ícone).
    NSGradient(colors: [NSColor(white: 0.97, alpha: 1), NSColor(red: 1, green: 0.93, blue: 0.85, alpha: 1)])!
        .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)

    func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style,
        ]
        NSAttributedString(string: string, attributes: attributes)
            .draw(in: NSRect(x: 30, y: top(y) - size * 1.6, width: width - 60, height: size * 1.6))
    }
    // Os ícones ficam em y=190; o título e as dicas ocupam o resto.
    text("Arraste a Prancheta para Aplicativos", size: 24, weight: .semibold, color: NSColor(white: 0.15, alpha: 1), y: 38)
    text("Se o Mac avisar que já existe uma, escolha Substituir.", size: 14, weight: .regular,
         color: NSColor(white: 0.35, alpha: 1), y: 318)
    text("Feche a Prancheta antes de substituir. Seu histórico e suas configurações continuam.", size: 12,
         weight: .regular, color: NSColor(white: 0.5, alpha: 1), y: 352)

    // Seta entre os dois ícones (centros em x=170 e x=490).
    let arrow = NSBezierPath()
    arrow.lineWidth = 6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 252, y: top(190)))
    arrow.line(to: NSPoint(x: 400, y: top(190)))
    arrow.move(to: NSPoint(x: 378, y: top(168)))
    arrow.line(to: NSPoint(x: 402, y: top(190)))
    arrow.line(to: NSPoint(x: 378, y: top(212)))
    NSColor(red: 1, green: 0.55, blue: 0.16, alpha: 1).setStroke()
    arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for (name, scale) in [("bg.png", 1.0), ("bg@2x.png", 2.0)] as [(String, CGFloat)] {
    let data = render(scale: scale).representation(using: .png, properties: [:])!
    try! data.write(to: output.appending(path: name))
}
