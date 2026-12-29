import AppKit

struct StripContext {
    let flags: Modifiers
    let appName: String
    let icon: NSImage?
    let entries: [Shortcut]
    var hasMore = false
}

/// Relative measurements, never a transform of a rendered view or bitmap.
struct StripAppearance: Equatable {
    static let scaleRange: ClosedRange<CGFloat> = 0.85...1.30
    static let textRange: ClosedRange<CGFloat> = 0.90...1.30
    static let transparencyRange: ClosedRange<CGFloat> = 0...1
    private static let storageKey = "appearance.v1"

    let scale: CGFloat
    let textScale: CGFloat
    let transparency: CGFloat

    init(scale: CGFloat = 1, textScale: CGFloat = 1, transparency: CGFloat = 0.75) {
        func bounded(_ value: CGFloat, _ range: ClosedRange<CGFloat>, _ fallback: CGFloat) -> CGFloat {
            value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
        }
        self.scale = bounded(scale, Self.scaleRange, 1)
        self.textScale = bounded(textScale, Self.textRange, 1)
        self.transparency = bounded(transparency, Self.transparencyRange, 0.75)
    }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        let values = defaults.dictionary(forKey: storageKey) as? [String: Double] ?? [:]
        return Self(scale: values["scale"] ?? 1, textScale: values["textScale"] ?? 1,
                    transparency: values["transparency"] ?? 0.75)
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(["scale": Double(scale), "textScale": Double(textScale),
                      "transparency": Double(transparency)], forKey: Self.storageKey)
    }

    // Keep labels fully opaque. At maximum transparency only the system glass remains.
    var surfaceOpacity: CGFloat {
        if transparency >= 0.75 { return 0.085 * ((1 - transparency) / 0.25) }
        return 1 - 0.915 * transparency / 0.75
    }
}

private func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
    ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

struct StripMetrics {
    let appearance: StripAppearance
    let labelFont: NSFont
    let titleFont: NSFont
    let appFont: NSFont
    private let key: NSFont
    private let arrow: NSFont
    private let longKey: NSFont
    private static let bigGlyphs = Set(["←","↑","→","↓","↩","↩︎","⌫","⎋","⇥","⌦"])

    init(_ appearance: StripAppearance) {
        self.appearance = appearance
        let factor = appearance.scale * appearance.textScale
        labelFont = .systemFont(ofSize: 13.5 * factor, weight: .medium)
        titleFont = .systemFont(ofSize: 15 * factor, weight: .semibold)
        appFont = .systemFont(ofSize: 12 * factor, weight: .medium)
        key = .systemFont(ofSize: 14 * factor, weight: .semibold)
        arrow = .systemFont(ofSize: 16 * factor, weight: .medium)
        longKey = .systemFont(ofSize: 12.5 * factor, weight: .semibold)
    }

    func keyFont(for name: String) -> NSFont {
        if Self.bigGlyphs.contains(name) { return arrow }
        return name.count >= 2 ? longKey : key
    }

    func points(_ value: CGFloat) -> CGFloat { round(value * appearance.scale) }
    func textPoints(_ value: CGFloat) -> CGFloat { round(value * appearance.scale * appearance.textScale) }
}

/// Measure cells once with the actual rendering fonts, then try additional rows
/// before dropping the lowest-priority entries on small displays.
struct StripLayout {
    struct Item {
        let shortcut: Shortcut
        let keyFrame: NSRect
        let captionFrame: NSRect
    }

    let metrics: StripMetrics
    let size: NSSize
    let tileFrame: NSRect
    let divider: CGFloat
    let items: [Item]
    let smallHeader: Bool

    init(context: StripContext, limit: CGFloat, appearance: StripAppearance = .init()) {
        let metrics = StripMetrics(appearance)
        self.metrics = metrics
        let p = metrics.points, f = metrics.textPoints
        let gap = p(23), inset = p(9)
        let keyCount = context.flags.ordered.count
        let badge = p(keyCount == 1 ? 50 : 25 + CGFloat(keyCount) * 20)
        let smallHeader = limit < max(p(650), f(530))
        self.smallHeader = smallHeader
        let nameWidth = max(p(84), textWidth(context.flags.keyName, metrics.titleFont) + 2,
                            min(f(115), textWidth(context.appName, metrics.appFont) + f(24)))
        let divider = p(19) + badge + (smallHeader ? 0 : nameWidth + p(13)) + p(20)
        self.divider = divider
        let start = divider + p(24)
        let end = p(context.hasMore ? 48 : 24)
        let available = max(0, floor(limit - start - end))
        let measurements: [(cap: CGFloat, text: CGFloat)] = context.entries.map { item in
            let key = max(p(29), textWidth(item.key, metrics.keyFont(for: item.key)) + p(12))
            let text = min(f(112), textWidth(item.title, metrics.labelFont) + 2)
            return (key, text)
        }
        var bestRows = 1
        var columns: [(cap: CGFloat, text: CGFloat)] = []
        var shown = measurements.count
        var total: CGFloat = 0
        outer: while shown > 0 {
            for rows in (shown <= 5 ? 1 : 2)...min(5, shown) {
                let n = (shown + rows - 1) / rows
                var widths: [(CGFloat, CGFloat)] = []
                for col in 0..<n {
                    let cells = measurements[(col*rows)..<min(shown, (col+1)*rows)]
                    let key = cells.map(\.cap).max() ?? 0
                    let text = cells.map(\.text).max() ?? 0
                    let caption = n == 1 ? min(text, max(f(16), available - key - inset)) : text
                    widths.append((key, caption))
                }
                let width = widths.reduce(0.0) { $0 + $1.0 + inset + $1.1 } + CGFloat(n - 1) * gap
                if width <= available {
                    bestRows = rows
                    columns = widths
                    total = width
                    break outer
                }
            }
            shown -= 1
        }
        let keyHeight = max(p(26), f(20) + p(6))
        let rowHeight = keyHeight + p(10)
        let height = max(p(76), CGFloat(bestRows) * rowHeight + p(24))
        size = NSSize(width: min(limit, start + total + end), height: height)
        tileFrame = NSRect(x: p(19), y: round((height - p(50))/2), width: badge, height: p(50))
        var x = start
        var placed: [Item] = []
        for (column, widths) in columns.enumerated() {
            let rowsInColumn = min(shown - column * bestRows, bestRows)
            for row in 0..<rowsInColumn {
                let shortcut = context.entries[column * bestRows + row]
                let y = round((height - CGFloat(rowsInColumn) * rowHeight) / 2 + CGFloat(row) * rowHeight + p(5))
                let cap = NSRect(x: x, y: y, width: widths.cap, height: keyHeight)
                let title = NSRect(x: cap.maxX + inset, y: y, width: widths.text, height: keyHeight)
                placed.append(Item(shortcut: shortcut, keyFrame: cap, captionFrame: title))
            }
            x += widths.cap + inset + widths.text + gap
        }
        items = placed
    }
}

final class StripView: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    private let model: StripContext
    private let geometry: StripLayout
    var appearanceSettings: StripAppearance { geometry.metrics.appearance }

    init(model: StripContext, layout: StripLayout) {
        self.model = model
        geometry = layout
        super.init(frame: NSRect(origin: .zero, size: layout.size))
        // Only the glass changes size. Keep glyphs at their measured size.
        autoresizingMask = []
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        let actions = layout.items.map {
            ($0.shortcut.isFavorite ? "收藏 " : "") + "\($0.shortcut.key) \($0.shortcut.title)"
        }.joined(separator: "，")
        setAccessibilityLabel("\(model.appName)，\(model.flags.keyName)，\(actions)" + (model.hasMore ? "，继续按住展开" : ""))
    }

    required init?(coder: NSCoder) { fatalError("No storyboard") }

    private var dark: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private func label(_ text: String, in rect: NSRect, font: NSFont, color: NSColor, center: Bool = false) {
        let style = NSMutableParagraphStyle()
        style.alignment = center ? .center : .left
        style.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style, .foregroundColor: color]
        let h = ceil((text as NSString).size(withAttributes: attributes).height)
        let box = NSRect(x: rect.minX, y: round((rect.midY - h/2) * 2) / 2, width: rect.width, height: h + 1)
        (text as NSString).draw(in: box, withAttributes: attributes)
    }

    override func draw(_ dirtyRect: NSRect) {
        let metrics = geometry.metrics
        let p = metrics.points, f = metrics.textPoints
        let isDark = dark
        let ink = isDark ? NSColor.white : NSColor(calibratedWhite: 0.06, alpha: 1)
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let alpha = reduced ? 1 : max(highContrast ? 0.42 : 0, appearanceSettings.surfaceOpacity)
        let surface = NSColor(calibratedWhite: isDark ? 0.08 : 0.98, alpha: alpha)
        surface.setFill()
        bounds.fill()
        drawBadge(in: geometry.tileFrame)
        if !geometry.smallHeader {
            let x = geometry.tileFrame.maxX + p(13)
            let width = geometry.divider - p(20) - x
            let title = NSRect(x: x, y: bounds.midY - f(21), width: width, height: f(20))
            label(model.flags.keyName, in: title, font: metrics.titleFont, color: ink)
            var caption = NSRect(x: x, y: bounds.midY + f(3), width: width, height: f(17))
            if let icon = model.icon {
                let iconRect = NSRect(x: caption.minX - 1, y: caption.minY, width: f(17), height: f(17))
                icon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                caption.origin.x += f(20)
                caption.size.width -= f(20)
            }
            label(model.appName, in: caption, font: metrics.appFont, color: ink.withAlphaComponent(highContrast ? 1 : 0.77))
        }
        ink.withAlphaComponent(isDark ? 0.2 : 0.17).setFill()
        let ruleHeight = min(p(56), bounds.height - p(32))
        NSRect(x: geometry.divider, y: bounds.midY - ruleHeight/2, width: 1, height: ruleHeight).fill()
        if model.hasMore {
            ink.withAlphaComponent(highContrast ? 0.9 : 0.58).setFill()
            for x in [-6, 0, 6] {
                NSBezierPath(ovalIn: NSRect(x: bounds.maxX - p(26) + p(CGFloat(x)) - p(3)/2,
                                           y: bounds.midY - p(3)/2, width: p(3), height: p(3))).fill()
            }
        }
        for entry in geometry.items {
            let cap = entry.keyFrame
            let shape = NSBezierPath(roundedRect: cap.insetBy(dx: 0.5, dy: 0.5), xRadius: p(7), yRadius: p(7))
            NSColor.black.withAlphaComponent(isDark ? 0.24 : 0.11).setFill()
            NSBezierPath(roundedRect: cap.offsetBy(dx: 0, dy: 1), xRadius: p(7), yRadius: p(7)).fill()
            let a = NSColor.white.withAlphaComponent(isDark ? 0.21 : 0.87)
            let b = NSColor.white.withAlphaComponent(isDark ? 0.115 : 0.61)
            NSGradient(starting: a, ending: b)?.draw(in: shape, angle: 90)
            if entry.shortcut.isFavorite {
                let gold = isDark ? NSColor(srgbRed: 1, green: 0.81, blue: 0.38, alpha: 1)
                                  : NSColor(srgbRed: 0.74, green: 0.44, blue: 0.03, alpha: 1)
                gold.withAlphaComponent(0.14).setFill()
                shape.fill()
                gold.withAlphaComponent(0.85).setStroke()
                shape.lineWidth = 1.2
            } else {
                NSColor.white.withAlphaComponent(isDark ? 0.23 : 0.75).setStroke()
                shape.lineWidth = 0.8
            }
            shape.stroke()
            label(entry.shortcut.key, in: cap, font: metrics.keyFont(for: entry.shortcut.key), color: ink, center: true)
            label(entry.shortcut.title, in: entry.captionFrame, font: metrics.labelFont, color: ink.withAlphaComponent(0.97))
        }
    }

    private func drawBadge(in rect: NSRect) {
        let p = geometry.metrics.points
        let palette: (NSColor, NSColor)
        if model.flags.contains(.command) {
            palette = (NSColor(srgbRed: 0.24, green: 0.78, blue: 1, alpha: 1),
                       NSColor(srgbRed: 0.12, green: 0.32, blue: 0.97, alpha: 1))
        } else if model.flags.contains(.option) {
            palette = (NSColor(srgbRed: 0.19, green: 0.86, blue: 0.78, alpha: 1),
                       NSColor(srgbRed: 0, green: 0.48, blue: 0.56, alpha: 1))
        } else {
            palette = (NSColor(srgbRed: 0.76, green: 0.61, blue: 1, alpha: 1),
                       NSColor(srgbRed: 0.44, green: 0.22, blue: 0.91, alpha: 1))
        }
        let badge = NSBezierPath(roundedRect: rect, xRadius: p(15), yRadius: p(15))
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowBlurRadius = p(8)
        glow.shadowOffset = NSSize(width: 0, height: -1.5)
        glow.shadowColor = palette.1.withAlphaComponent(0.32)
        glow.set()
        palette.1.setFill()
        badge.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: palette.0, ending: palette.1)?.draw(in: badge, angle: 65)
        NSColor.white.withAlphaComponent(0.44).setStroke()
        badge.lineWidth = 0.9
        badge.stroke()
        let keys = model.flags.ordered
        if keys.count == 1 {
            let symbol = model.flags.contains(.command) ? "command" : model.flags.contains(.option) ? "option" : "control"
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: p(26), weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
            if let art = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig) {
                let mark = NSRect(x: rect.midX - art.size.width/2, y: rect.midY - art.size.height/2, width: art.size.width, height: art.size.height)
                art.draw(in: mark, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                return
            }
        }
        label(model.flags.symbols, in: rect, font: .systemFont(ofSize: p(21), weight: .semibold), color: .white, center: true)
    }
}
