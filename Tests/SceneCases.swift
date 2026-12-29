import AppKit

func runSceneCases() {
    let blender = "org.blenderfoundation.blender"
    let roblox = "com.Roblox.RobloxStudio"
    let safari = "com.apple.Safari"
    let apps: [(String, [ShortcutScene])] = [
        (blender, [.object, .mesh, .sculpt]), (roblox, [.studio, .script]),
        (safari, [.web, .text]), ("com.apple.SafariTechnologyPreview", [.web, .text])
    ]
    precondition(ShortcutScene.choices(for: nil).isEmpty)
    precondition(ShortcutScene.choices(for: "com.apple.finder").isEmpty)
    let options: [Modifiers] = [.command, .option, .control, .shift]
    for (app, scenes) in apps {
        precondition(ShortcutScene.choices(for: app.uppercased()) == scenes)
        for mask in 0..<16 {
            var flags: Modifiers = []
            for (index, value) in options.enumerated() where mask & (1 << index) != 0 {
                flags.insert(value)
            }
            let base = Suggestions.all(for: flags, bundleID: app)
            for scene in ShortcutScene.allCases {
                let items = scene.applying(to: base, for: flags, bundleID: app)
                if !scenes.contains(scene) { precondition(items == base) }
                precondition(Set(items.map(\.key)).count == items.count)
                precondition(items.allSatisfy { !$0.title.isEmpty && !$0.key.isEmpty })
                if flags.isDisjoint(with: .primaryKeys) { precondition(items.isEmpty) }
                if [.command, .option, .control].contains(flags) { precondition(!items.isEmpty) }
                if flags == [.command, .shift] {
                    precondition(items.contains(Shortcut(key: "4", title: "选区截图")))
                }
            }
        }
    }

    func action(_ scene: ShortcutScene, _ flags: Modifiers, _ key: String) -> String? {
        let id = apps.first { $0.1.contains(scene) }!.0
        let base = Suggestions.all(for: flags, bundleID: id)
        return scene.applying(to: base, for: flags, bundleID: id).first { $0.key == key }?.title
    }
    for chord: Modifiers in [.command, .control] {
        precondition(action(.object, chord, "B") == "设置渲染框")
        precondition(action(.object, chord, "R") == nil)
        precondition(action(.mesh, chord, "B") == "边倒角")
        precondition(action(.mesh, chord, "R") == "网格环切")
        precondition(action(.mesh, chord, "J") == nil)
        precondition(action(.mesh, chord.union(.shift), "B") == "顶点倒角")
        precondition(action(.sculpt, chord, "I") == "反转遮罩")
        precondition(action(.sculpt, chord, "B") == nil)
        precondition(action(.sculpt, chord, "R") == nil)
    }
    precondition(action(.sculpt, .option, "M") == "清除遮罩")
    precondition(action(.sculpt, .command, "W") == nil)
    precondition(action(.sculpt, .control, "W") == "扩展面组")
    precondition(action(.studio, .command, "D") == "创建对象副本")
    precondition(action(.script, .command, "D") == "下个匹配加光标")
    precondition(action(.studio, .command, "/") == nil)
    precondition(action(.script, .command, "G") == nil)
    precondition(action(.web, .command, "↑") == "网页顶部")
    precondition(action(.text, .command, "↑") == "移至文首")
    precondition(action(.text, .option, "⌫") == "删除左侧词")
    precondition(action(.web, .option, "⌫") == nil)
    print("三类应用的七个场景、修饰键组合和同键不同动作检查通过")
}
