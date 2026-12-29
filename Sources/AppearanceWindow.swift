import AppKit
import SwiftUI

final class AppearanceWindow {
    private var controller: NSWindowController?

    func show(onPreview: @escaping () -> Void) {
        let window: NSWindow
        if let current = controller?.window {
            window = current
        } else {
            window = AppearancePanel(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable],
                                     backing: .buffered, defer: false)
            window.title = "提示条外观"
            window.isReleasedWhenClosed = false
            controller = NSWindowController(window: window)
        }
        let editor = AppearanceEditor(preview: onPreview, close: { [weak window] in window?.performClose(nil) })
        let host = NSHostingController(rootView: editor)
        window.contentViewController = host
        window.setContentSize(host.view.fittingSize)
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        onPreview()
    }
}

private final class AppearancePanel: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.shortcutKeys) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

// The standalone Command Line Tools don't ship the SwiftUI State macro plugin.
private typealias AppearanceState<Value> = SwiftUI.State<Value>

private struct AppearanceEditor: View {
    let preview: () -> Void
    let close: () -> Void
    @AppearanceState private var appearance = StripAppearance.load()

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            HStack(spacing: 13) {
                Image(systemName: "slider.horizontal.3")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.blue.gradient)
                    .frame(width: 42, height: 42)
                    .glassEffect(.regular, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("自定提示条").font(.title2.bold())
                    Text("调整后自动保存，可在屏幕下方预览。")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }
            VStack(spacing: 14) {
                adjustment("面板大小", symbol: "rectangle.expand.vertical",
                           range: StripAppearance.scaleRange, key: \.scale)
                Divider()
                adjustment("文字大小", symbol: "textformat.size",
                           range: StripAppearance.textRange, key: \.textScale)
                Divider()
                adjustment("玻璃透明度", symbol: "circle.lefthalf.filled",
                           range: StripAppearance.transparencyRange, key: \.transparency)
            }
            .padding(17)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 16))

            HStack(spacing: 10) {
                Button("恢复默认") { update(StripAppearance()) }
                    .disabled(appearance == StripAppearance())
                Spacer()
                Button("预览提示条", action: preview)
                Button("完成", action: close)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(23)
        .frame(width: 478)
    }

    private func adjustment(_ title: String, symbol: String, range: ClosedRange<CGFloat>,
                            key: KeyPath<StripAppearance, CGFloat>) -> some View {
        let percent = Int((appearance[keyPath: key] * 100).rounded())
        let value = Binding<Double>(get: {
            Double((appearance[keyPath: key] * 100).rounded())
        }, set: { newValue in
            let amount = CGFloat(newValue.rounded() / 100)
            update(StripAppearance(scale: key == \.scale ? amount : appearance.scale,
                                   textScale: key == \.textScale ? amount : appearance.textScale,
                                   transparency: key == \.transparency ? amount : appearance.transparency))
        })
        let limits = Double(range.lowerBound * 100)...Double(range.upperBound * 100)
        return HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(title).frame(width: 76, alignment: .leading)
            Slider(value: value, in: limits, step: 5) { Text(title) }
            .labelsHidden()
            .accessibilityValue(Text("\(percent)%"))
            Text("\(percent)%")
                .font(.callout.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .frame(height: 28)
    }

    private func update(_ value: StripAppearance) {
        guard value != appearance else { return }
        appearance = value
        value.save()
        preview()
    }
}
