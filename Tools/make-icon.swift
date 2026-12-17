// Generate the Prancheta icon (1024×1024) and the macOS size set.
// Usage: swift Tools/make-icon.swift <AppIcon.appiconset folder>
import AppKit

let size: CGFloat = 1024

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func render() -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext

    // Icon base: rounded square on the macOS grid (824 px, corners ~185 px).
    let base = CGRect(x: 100, y: 100, width: 824, height: 824)
    let basePath = roundedRect(base, 185)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.28))
    context.addPath(basePath)
    context.setFillColor(color(0xFF8A2A))
    context.fillPath()
    context.restoreGState()

    // Orange gradient (lighter at the top).
    context.saveGState()
    context.addPath(basePath)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [color(0xFFC14D), color(0xFF7A21), color(0xF2561D)] as CFArray,
                              locations: [0, 0.6, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // Soft highlight at the top.
    context.setFillColor(color(0xFFFFFF, 0.10))
    context.fillEllipse(in: CGRect(x: -100, y: 620, width: 1224, height: 600))
    context.restoreGState()

    // Tilted rear sheet: suggests history (several saved things).
    context.saveGState()
    context.translateBy(x: 512, y: 500)
    context.rotate(by: -0.10)
    context.translateBy(x: -512, y: -500)
    context.setShadow(offset: CGSize(width: 0, height: -8), blur: 20, color: color(0x7A2600, 0.25))
    context.addPath(roundedRect(CGRect(x: 292, y: 186, width: 500, height: 600), 46))
    context.setFillColor(color(0xFFE2C2))
    context.fillPath()
    context.restoreGState()

    // Clipboard sheet.
    let paper = CGRect(x: 262, y: 196, width: 500, height: 610)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0x7A2600, 0.35))
    context.addPath(roundedRect(paper, 46))
    context.setFillColor(color(0xFFFCF6))
    context.fillPath()
    context.restoreGState()

    // "Text" lines: the first in orange, like a title.
    let lines: [(width: CGFloat, hex: UInt32, height: CGFloat)] = [
        (300, 0xFF7A21, 34), (380, 0xE4DED4, 26), (330, 0xE4DED4, 26), (360, 0xE4DED4, 26), (240, 0xE4DED4, 26),
    ]
    var y: CGFloat = 640
    for line in lines {
        context.addPath(roundedRect(CGRect(x: 322, y: y, width: line.width, height: line.height), line.height / 2))
        context.setFillColor(color(line.hex))
        context.fillPath()
        y -= line.height + 40
    }

    // Metal clip at the top, with the hanging hole inside it.
    let clip = CGRect(x: 382, y: 744, width: 260, height: 116)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: color(0x000000, 0.35))
    context.addPath(roundedRect(clip, 34))
    context.setFillColor(color(0x34343C))
    context.fillPath()
    context.restoreGState()
    // Reflection on the bottom of the clip.
    context.addPath(roundedRect(CGRect(x: 400, y: 760, width: 224, height: 18), 9))
    context.setFillColor(color(0xFFFFFF, 0.14))
    context.fillPath()
    // Hole: shows the orange background through the metal.
    context.setFillColor(color(0xFFB347))
    context.fillEllipse(in: CGRect(x: 490, y: 798, width: 44, height: 44))

    return rep
}

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.appiconset")
try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let master = render()
let masterImage = NSImage(size: NSSize(width: size, height: size))
masterImage.addRepresentation(master)

// Sizes used by macOS (points × scale).
var entries: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let file = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        masterImage.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: output.appending(path: file))
        entries.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": file])
    }
}

let contents: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: output.appending(path: "Contents.json"))
try master.representation(using: .png, properties: [:])!.write(to: output.deletingLastPathComponent().appending(path: "../../Tools/icon-1024.png").standardizedFileURL)
print("Icon generated at \(output.path)")
