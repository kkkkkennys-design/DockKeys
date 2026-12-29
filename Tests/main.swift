import AppKit

let application = NSApplication.shared
var trigger = Trigger()
func tick(_ flags: Modifiers, _ now: Double, _ input: UInt32 = 0, skip: Bool = false) -> Trigger.Action {
    trigger.update(flags: flags, now: now, delay: 0.25, inputCount: input, skip: skip)
}
precondition(tick(.shift, 0) == .none)
precondition(tick(.command, 1) == .none)
precondition(tick(.command, 1.20) == .none)
precondition(tick([], 1.22) == .none)
precondition(tick(.command, 2) == .none)
precondition(tick([.command, .capsLock], 2.25) == .present(.command))
precondition(tick([.command, .shift], 2.30) == .present([.command, .shift]))
precondition(tick([.command, .option], 2.36) == .present([.command, .option]))
precondition(tick(.option, 2.5) == .present(.option))
precondition(tick(.option, 2.6, 1) == .hide)
precondition(tick(.control, 2.9, 1) == .none)
precondition(tick([], 3.1, 1) == .none)
precondition(tick(.control, 3.2, 1) == .none)
precondition(tick(.control, 3.5, 1) == .present(.control))
precondition(tick(.control, 3.55, 1, skip: true) == .hide)
precondition(tick(.control, 3.60, 1) == .none)
precondition(tick([], 4) == .none)
precondition(tick(.command, 4.1, 2, skip: true) == .none)
precondition(tick(.command, 4.6, 2) == .none)
precondition(tick([], 4.7, 2) == .none)
precondition(tick(.command, 5, 2) == .none)
precondition(tick(.command, 5.1, 3) == .none)
precondition(tick(.command, 5.6, 3) == .none)
precondition(tick([], 6, 3) == .none)
precondition(trigger.update(flags: .option, now: 7, delay: 0, inputCount: 0) == .present(.option))
precondition(tick([], 7.1) == .hide)
print("触发、组合切换、松开、输入抑制与安全输入测试通过")

let identifiers = ["unknown", "com.apple.finder", "com.apple.Safari", "com.google.Chrome",
                   "com.microsoft.edgemac", "com.brave.browser", "org.mozilla.firefox", "com.apple.TextEdit",
                   "com.apple.iWork.Pages", "com.microsoft.VSCode", "com.apple.Terminal", "com.openai.codex",
                   "org.blenderfoundation.blender", "com.Roblox.RobloxStudio"]
let options: [Modifiers] = [.command, .shift, .control, .option]
var combinations = 0
var layouts = 0
for id in identifiers {
    for bits in 0..<16 {
        var flags = Modifiers()
        for (index, option) in options.enumerated() where bits & (1 << index) != 0 { flags.insert(option) }
        let entries = Suggestions.entries(for: flags, bundleID: id)
        combinations += 1
        if flags.isDisjoint(with: .primaryKeys) { precondition(entries.isEmpty) }
        if [.command, .option, .control, [.shift, .command], [.option, .command]].contains(flags) {
            precondition(!entries.isEmpty)
        }
        precondition(Set(entries.map(\.key)).count == entries.count && entries.count <= 14, "\(flags) \(id)")
        guard !entries.isEmpty else { continue }
        let context = StripContext(flags: flags, appName: "Roblox Studio", icon: nil, entries: entries)
        for width in [CGFloat(370), 500, 630, 650, 840, 1024, 1250] {
            let layout = StripLayout(context: context, limit: width)
            precondition(!layout.items.isEmpty && layout.size.width <= width, "\(width), \(flags), \(id)")
            if width >= 840 { precondition(layout.items.count == entries.count) }
            let bounds = NSRect(origin: .zero, size: layout.size)
            let cells = layout.items.map { $0.keyFrame.union($0.captionFrame) }
            for (i, rect) in cells.enumerated() {
                precondition(bounds.contains(rect))
                precondition(rect.minX > layout.divider)
                precondition(!cells.dropFirst(i + 1).contains { $0.intersects(rect) })
            }
            layouts += 1
        }
    }
}
print("\(combinations) 组应用与按键检查通过，\(layouts) 次布局均在可用区域内且无重叠")

runLibraryCases()
runSystemCases()
runCustomCases()
runSceneCases()
runSceneDetectionCases()
runExclusionCases()
