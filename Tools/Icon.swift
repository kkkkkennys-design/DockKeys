import AppKit

// Render the application icon at each native Finder scale.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for length in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = length * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        image.size = NSSize(width: 1024, height: 1024)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        let base = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 205, yRadius: 205)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
        shadow.shadowBlurRadius = 22
        shadow.shadowOffset = NSSize(width: 0, height: -13)
        shadow.set()
        NSColor.systemBlue.setFill()
        base.fill()
        NSGraphicsContext.restoreGraphicsState()
        let cyan = NSColor(srgbRed: 0.12, green: 0.86, blue: 1, alpha: 1)
        let blue = NSColor(srgbRed: 0.04, green: 0.40, blue: 1, alpha: 1)
        let indigo = NSColor(srgbRed: 0.25, green: 0.14, blue: 0.79, alpha: 1)
        NSGradient(colors: [cyan, blue, indigo])?.draw(in: base, angle: -65)
        let cap = NSBezierPath(roundedRect: NSRect(x: 168, y: 187, width: 688, height: 671), xRadius: 154, yRadius: 154)
        NSGradient(starting: NSColor.white.withAlphaComponent(0.33), ending: NSColor.white.withAlphaComponent(0.03))?.draw(in: cap, angle: -75)
        cap.lineWidth = 9
        NSColor.white.withAlphaComponent(0.53).setStroke()
        cap.stroke()
        let cmd = NSBezierPath()
        cmd.lineCapStyle = .round
        cmd.lineWidth = 54
        let d: CGFloat = 117, r: CGFloat = 91
        let cx: CGFloat = 512, cy: CGFloat = 522
        cmd.move(to: NSPoint(x: cx - d, y: cy - d))
        cmd.line(to: NSPoint(x: cx - d, y: cy + d + r))
        cmd.appendArc(withCenter: NSPoint(x: cx - d - r, y: cy + d + r), radius: r, startAngle: 0, endAngle: 270)
        cmd.line(to: NSPoint(x: cx + d + r, y: cy + d))
        cmd.appendArc(withCenter: NSPoint(x: cx + d + r, y: cy + d + r), radius: r, startAngle: 270, endAngle: 540)
        cmd.line(to: NSPoint(x: cx + d, y: cy - d - r))
        cmd.appendArc(withCenter: NSPoint(x: cx + d + r, y: cy - d - r), radius: r, startAngle: 180, endAngle: 450)
        cmd.line(to: NSPoint(x: cx - d - r, y: cy - d))
        cmd.appendArc(withCenter: NSPoint(x: cx - d - r, y: cy - d - r), radius: r, startAngle: 90, endAngle: 360)
        cmd.close()
        NSColor.white.setStroke()
        cmd.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let url = output.appendingPathComponent("icon_\(length)x\(length)\(suffix).png")
        try image.representation(using: .png, properties: [:])!.write(to: url)
    }
}
