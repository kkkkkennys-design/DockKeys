// Build separately: mkdir -p build
// xcrun swiftc Sources/{Trigger,ShortcutCatalog,CreativeKeys,Suggestions,SceneShortcuts,StripView}.swift Tools/Preview.swift -o build/Preview
// build/Preview
//
// Draw the real StripView offscreen. The wallpaper and glass backing are
// illustrations: NSGlassEffectView normally samples a live WindowServer backdrop.
import AppKit

// Fixed accessibility appearance inputs for this executable only.
enum NSWorkspace {
    static let shared = Defaults()
    struct Defaults {
        let accessibilityDisplayShouldIncreaseContrast = false
        let accessibilityDisplayShouldReduceTransparency = false
    }
}

@main
struct Preview {
    static let width: CGFloat = 1100
    static let height: CGFloat = 688

    static func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    static func glow(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ ink: NSColor) {
        let cg = NSGraphicsContext.current!.cgContext
        cg.saveGState()
        cg.translateBy(x: x, y: y)
        cg.scaleBy(x: rx, y: ry)
        NSGradient(colors: [ink, ink.withAlphaComponent(ink.alphaComponent * 0.44),
                            ink.withAlphaComponent(0)])!
            .draw(fromCenter: .zero, radius: 0, toCenter: .zero, radius: 1, options: [])
        cg.restoreGState()
    }

    static func wallpaper() {
        let canvas = NSRect(x: 0, y: 0, width: width, height: height)
        NSGradient(colors: [color(0x07132e), color(0x171833), color(0x201237)])!.draw(in: canvas, angle: 17)
        glow(160, 198, 580, 360, color(0x255edd, 0.66))
        glow(873, 352, 520, 390, color(0x8243f9, 0.54))
        glow(650, 0, 530, 265, color(0x4534bc, 0.55))
        let wave = NSBezierPath()
        wave.move(to: .init(x: 0, y: 167))
        wave.curve(to: .init(x: 646, y: 253), controlPoint1: .init(x: 285, y: 0),
                   controlPoint2: .init(x: 383, y: 379))
        wave.curve(to: .init(x: width, y: -20), controlPoint1: .init(x: 861, y: 149),
                   controlPoint2: .init(x: 866, y: 3))
        wave.line(to: .init(x: width, y: height))
        wave.line(to: .init(x: 0, y: height))
        wave.close()
        NSGradient(colors: [color(0x326af3, 0.22), color(0x0b1749, 0.80),
                            color(0x774bfc, 0.27)])!.draw(in: wave, angle: 14)
        NSGraphicsContext.saveGraphicsState()
        wave.addClip()
        glow(55, 101, 420, 175, color(0x40d6ff, 0.71))
        glow(905, 103, 365, 164, color(0x9375ff, 0.63))
        NSGraphicsContext.restoreGraphicsState()
        let fold = NSBezierPath()
        fold.move(to: .init(x: 0, y: 480))
        fold.curve(to: .init(x: width, y: 227), controlPoint1: .init(x: 414, y: 379),
                   controlPoint2: .init(x: 480, y: 102))
        fold.line(to: .init(x: width, y: height))
        fold.line(to: .init(x: 0, y: height))
        fold.close()
        NSGradient(colors: [color(0x4235dc, 0.08), color(0x211660, 0.63),
                            color(0x080c32, 0.62)])!.draw(in: fold, angle: 80)
        NSGraphicsContext.saveGraphicsState()
        fold.addClip()
        glow(938, 119, 448, 173, color(0xec9dff, 0.59))
        NSGraphicsContext.restoreGraphicsState()
        glow(95, 600, 443, 355, color(0x263dd7, 0.53))
        glow(845, 680, 510, 365, color(0x9937cd, 0.45))
    }

    static func heading(_ title: String, _ subtitle: String, at y: CGFloat) {
        let string = NSMutableAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 23, weight: .semibold),
            .foregroundColor: NSColor.white
        ])
        string.append(NSAttributedString(string: "   ·   " + subtitle, attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: color(0xdde7ff, 0.91)
        ]))
        let size = string.size()
        string.draw(at: .init(x: round((width - size.width) / 2), y: round(y - size.height / 2)))
    }

    static func sample(_ id: String, _ flags: Modifiers, _ scene: ShortcutScene,
                       pins: [String], symbol: String, tint: Int) -> StripContext {
        let base = Suggestions.all(for: flags, bundleID: id)
        let rows = scene.applying(to: base, for: flags, bundleID: id)
        let favorites = pins.map { key in
            var entry = rows.first { $0.key == key }!
            entry.isFavorite = true
            return entry
        }
        let entries = favorites + rows.filter { !pins.contains($0.key) }
        precondition(entries.count == rows.count)
        let colors = NSImage.SymbolConfiguration(paletteColors: [color(tint)])
        let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(colors)
        return StripContext(flags: flags, appName: scene.title, icon: icon, entries: entries)
    }

    static func strip(_ model: StripContext, at y: CGFloat) {
        let layout = StripLayout(context: model, limit: width - 70, appearance: StripAppearance(textScale: 1.3))
        precondition(layout.items.count == model.entries.count)
        print(model.appName, layout.items.count, layout.size)
        let view = StripView(model: model, layout: layout)
        view.appearance = NSAppearance(named: .darkAqua)
        let size = layout.size
        let rect = NSRect(x: round((width - size.width) / 2), y: y, width: size.width, height: size.height)
        let path = NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = color(0x00051c, 0.53)
        shadow.shadowBlurRadius = 22
        shadow.shadowOffset = .init(width: 0, height: 10)
        shadow.set()
        color(0x12182b, 0.8).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        NSGradient(colors: [color(0xf2feff, 0.12), color(0xd0e4ff, 0.04),
                            color(0x383957, 0.15)])!.draw(in: rect, angle: 90)
        glow(rect.minX, rect.minY, 397, 118, color(0x528dff, 0.23))
        glow(rect.maxX, rect.maxY, 396, 151, color(0xb58bff, 0.20))
        NSGraphicsContext.current!.cgContext.translateBy(x: rect.minX, y: rect.minY)
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        let cg = NSGraphicsContext.current!.cgContext
        cg.addPath(path.cgPath)
        cg.setLineWidth(1.2)
        cg.replacePathWithStrokedPath()
        cg.clip()
        NSGradient(colors: [color(0xd6faff, 0.72), color(0xb5d9ff, 0.18), color(0xbcaaff, 0.52)])!
            .draw(in: rect.insetBy(dx: -2, dy: -2), angle: 70)
        NSGraphicsContext.restoreGraphicsState()
    }

    static func main() throws {
        let safari = sample("com.apple.Safari", .command, .web,
                            pins: ["L", "F"], symbol: "safari", tint: 0x94dfff)
        let blender = sample("org.blenderfoundation.blender", .control, .mesh,
                             pins: ["B", "R"], symbol: "cube.transparent", tint: 0xffb769)

        let cg = CGContext(data: nil, width: Int(width * 2), height: Int(height * 2),
                           bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.translateBy(x: 0, y: height * 2)
        cg.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        NSAppearance(named: .darkAqua)!.performAsCurrentDrawingAppearance {
            wallpaper()
            heading("按住 ⌘", "Safari 网页浏览", at: 46)
            strip(safari, at: 83)
            heading("按住 ⌃", "Blender 网格编辑", at: 371)
            strip(blender, at: 408)
        }
        NSGraphicsContext.restoreGraphicsState()
        let bitmap = NSBitmapImageRep(cgImage: cg.makeImage()!)
        bitmap.size = .init(width: width, height: height)
        let file = URL(fileURLWithPath: "Preview/DockKeys.png")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bitmap.representation(using: .png, properties: [:])!.write(to: file, options: .atomic)
    }
}
