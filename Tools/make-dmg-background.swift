// Draw the bilingual DMG background at 1x and 2x for build-dmg.sh.
import AppKit

let width: CGFloat = 840, height: CGFloat = 600
let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func render(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height) // Logical points; pixel dimensions follow the scale.
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    func top(_ y: CGFloat) -> CGFloat { height - y }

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
    // Icon centers are at y=190; all instructions stay outside the icon row.
    text("Drag Prancheta to Applications", size: 22, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 30)
    text("Arraste a Prancheta para Aplicativos", size: 16, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 66)
    text("If your Mac says one already exists, choose Replace.", size: 18, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 300)
    text("Se o Mac avisar que já existe uma, escolha Substituir.", size: 14, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 332)
    text("Quit Prancheta before replacing. Your history and settings stay.", size: 18, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 378)
    text("Feche a Prancheta antes de substituir. Seu histórico e suas configurações continuam.", size: 14, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 410)
    text("macOS blocked it? System Settings → Privacy & Security → Open Anyway", size: 18, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 462)
    text("O macOS bloqueou? Ajustes do Sistema → Privacidade e Segurança → Abrir Mesmo Assim", size: 14, weight: .regular, color: NSColor(white: 0.2, alpha: 1), y: 494)

    // Arrow from Prancheta to Applications.
    let arrow = NSBezierPath()
    arrow.lineWidth = 6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 242, y: top(190)))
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
