import AppKit
import QuartzCore

final class PassivePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class StripPanel {
    private let panel: PassivePanel
    private let glass = NSGlassEffectView(frame: .zero)
    private let content = NSView(frame: .zero)
    private var link: CADisplayLink?
    private var currentRect = NSRect.zero
    private var motion: Motion?
    private var radiusLimit: CGFloat = 30

    // Keep the window still while the glass grows inside it. The old and new
    // strips are centered independently, without ever stretching their text.
    private struct Motion {
        let start = CACurrentMediaTime()
        let from: NSRect
        let to: NSRect
        let initialAlpha: CGFloat
        let duration: TimeInterval
        let incoming: NSView?
        let outgoing: NSView?
        let outgoingAlpha: CGFloat
    }

    init() {
        panel = PassivePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.title = "DockKeys 快捷键提示"
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.animationBehavior = .none
        glass.style = .regular
        content.autoresizingMask = [.width, .height]
        content.wantsLayer = true
        content.clipsToBounds = true
        glass.contentView = content
        let canvas = NSView(frame: .zero)
        canvas.wantsLayer = true
        canvas.addSubview(glass)
        panel.contentView = canvas
    }

    func show(_ context: StripContext) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else {
            hide(immediate: true)
            return
        }
        let space = screen.visibleFrame
        let appearance = StripAppearance.load()
        let limit = min(space.width - 32, round(1250 * appearance.scale))
        let layout = StripLayout(context: context, limit: limit, appearance: appearance)
        guard !layout.items.isEmpty, layout.size.height + 12 <= space.height else { hide(); return }
        let target = NSRect(x: round(space.midX - layout.size.width/2), y: round(space.minY + 12),
                            width: layout.size.width, height: layout.size.height)
        cancelMotion()
        let continuing = panel.isVisible && space.contains(currentRect) && panel.screen == screen
        let old = continuing ? content.subviews.max(by: { $0.alphaValue < $1.alphaValue }) : nil
        let restyling = continuing && (old as? StripView)?.appearanceSettings != appearance
        radiusLimit = layout.metrics.points(30)
        for view in content.subviews where view !== old { view.removeFromSuperview() }
        let strip = StripView(model: context, layout: layout)
        strip.alphaValue = 0
        content.addSubview(strip)
        if !continuing {
            currentRect = target.insetBy(dx: round(target.width * 0.09), dy: 3).offsetBy(dx: 0, dy: -6)
            panel.alphaValue = 0
        }
        let change = Motion(from: currentRect, to: target, initialAlpha: panel.alphaValue,
                            duration: continuing ? 0.21 : 0.18, incoming: strip,
                            outgoing: old, outgoingAlpha: old?.alphaValue ?? 0)
        // Repeated slider changes must not restart the crossfade on every tick.
        if restyling || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            finish(change)
        } else {
            panel.setFrame(currentRect.union(target), display: false)
            placeGlass(currentRect)
            start(change, on: screen)
        }
        panel.orderFrontRegardless()
    }

    func hide(immediate: Bool = false) {
        guard panel.isVisible || motion != nil else { return }
        guard !immediate, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let screen = panel.screen, panel.alphaValue > 0 else {
            dismiss()
            return
        }
        if let motion, motion.incoming == nil { return }
        cancelMotion()
        let end = currentRect.insetBy(dx: round(currentRect.width * 0.025), dy: 3)
        start(Motion(from: currentRect, to: end, initialAlpha: panel.alphaValue,
                     duration: 0.115, incoming: nil, outgoing: nil, outgoingAlpha: 0), on: screen)
    }

    private func placeGlass(_ rect: NSRect) {
        currentRect = rect
        glass.frame = rect.offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY)
        glass.cornerRadius = min(radiusLimit, rect.height * 0.34)
        content.frame = glass.bounds
        content.layer?.cornerRadius = glass.cornerRadius
        for view in content.subviews {
            view.setFrameOrigin(NSPoint(x: round((rect.width - view.frame.width) / 2),
                                        y: round((rect.height - view.frame.height) / 2)))
        }
        panel.invalidateShadow()
    }

    private func start(_ change: Motion, on screen: NSScreen) {
        motion = change
        let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    private func cancelMotion() {
        link?.invalidate()
        link = nil
        motion = nil
    }

    @objc private func tick(_ sender: CADisplayLink) {
        guard sender === link, let change = motion else { return }
        let t = CGFloat(max(0, (CACurrentMediaTime() - change.start) / change.duration))
        if t >= 1 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            finish(change)
            return
        }
        let hiding = change.incoming == nil
        let eased = hiding ? t * t : 1 - (1 - t) * (1 - t) * (1 - t)
        func interpolate(_ a: CGFloat, _ b: CGFloat) -> CGFloat { round(a + (b - a) * eased) }
        let a = change.from, b = change.to
        placeGlass(NSRect(x: interpolate(a.minX, b.minX), y: interpolate(a.minY, b.minY),
                          width: interpolate(a.width, b.width), height: interpolate(a.height, b.height)))
        if hiding {
            panel.alphaValue = change.initialAlpha * (1 - t)
        } else {
            panel.alphaValue = change.initialAlpha + (1 - change.initialAlpha) * eased
            change.outgoing?.alphaValue = change.outgoingAlpha * max(0, 1 - t / 0.42)
            let delay: CGFloat = change.outgoing == nil ? 0 : 0.29
            let fade = max(0, (t - delay) / (1 - delay))
            change.incoming?.alphaValue = fade * (2 - fade)
        }
    }

    private func finish(_ change: Motion) {
        guard let strip = change.incoming else { dismiss(); return }
        cancelMotion()
        change.outgoing?.removeFromSuperview()
        panel.setFrame(change.to, display: false)
        placeGlass(change.to)
        strip.alphaValue = 1
        panel.alphaValue = 1
    }

    private func dismiss() {
        cancelMotion()
        panel.orderOut(nil)
        for view in content.subviews { view.removeFromSuperview() }
    }
}
