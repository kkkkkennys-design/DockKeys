import AppKit

func runLibraryCases() {
    var trigger = Trigger()
    func step(_ now: TimeInterval, _ flags: Modifiers = .command, _ input: UInt32 = 0,
              _ delay: TimeInterval = 0.25) -> Trigger.Action {
        trigger.update(flags: flags, now: now, delay: delay, inputCount: input)
    }
    precondition(step(0) == .none)
    precondition(step(0.249) == .none)
    precondition(step(0.25) == .present(.command))
    precondition(step(0.899) == .none)
    precondition(step(0.90) == .expand(.command))
    precondition(step(0.95) == .none)
    precondition(step(0.96, [.command, .shift]) == .present([.command, .shift]))
    precondition(trigger.expanded)
    precondition(step(1.2, .command, 1) == .hide)
    precondition(step(1.4, .command, 1) == .none)
    precondition(step(1.41, []) == .none && !trigger.expanded)
    precondition(step(2.0, .option, 2, 1) == .none)
    precondition(step(3.0, .option, 2, 1) == .present(.option))
    precondition(step(3.39, .option, 2, 1) == .none)
    precondition(step(3.41, .option, 2, 1) == .expand(.option))
    precondition(step(3.43, []) == .hide)
    print("紧凑、长按展开、组合切换、延迟和收起通过")

    let suite = "DockKeys.Tests." + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else { preconditionFailure() }
    defer { defaults.removePersistentDomain(forName: suite) }
    let blender = "org.blenderfoundation.blender"
    let config = ScenePreferences(defaults: defaults)
    config.set(.mesh, for: blender)
    precondition(ScenePreferences(defaults: defaults).manual(blender.uppercased()) == .mesh)
    precondition(config.manual("com.apple.Safari") == nil)
    config.set(nil, for: blender)
    precondition(config.manual(blender) == nil)

    func makeLibrary() -> ShortcutLibrary {
        ShortcutLibrary(favorites: FavoriteStore(defaults: defaults),
                        system: SystemShortcuts(records: [:]), custom: CustomBindings(defaults: defaults))
    }
    let list = makeLibrary()
    let all = list.entries(blender, .command, scene: .mesh)
    precondition(all.count > 14)
    for item in all.suffix(9).reversed() { list.toggle(blender, .command, item, scene: .mesh) }
    let restored = makeLibrary()
    let actual = restored.entries(blender, .command, scene: .mesh)
    precondition(actual.filter(\.isFavorite).count == 8)
    precondition(actual.prefix(8).map(\.key) == Array(all.suffix(8).reversed()).map(\.key))
    precondition(!restored.entries(blender, .command, scene: .object).contains(where: \.isFavorite))
    precondition(!restored.entries(blender, .option, scene: .mesh).contains(where: \.isFavorite))
    precondition(!restored.entries(nil, .command).contains(where: \.isFavorite))
    restored.toggle(blender, .command, actual[0], scene: .mesh)
    precondition(makeLibrary().entries(blender, .command, scene: .mesh).filter(\.isFavorite).count == 7)

    let menus = MenuBindings(global: ["另存为…": "@$s", "拷贝": "@c"],
                             local: ["拷贝": "@~c", "编辑\u{1b}插入": "^j", "忽略": "bad"])
    precondition(menus.applying(to: [Shortcut(key: "C", title: "拷贝")], for: .command).isEmpty)
    precondition(menus.applying(to: [], for: [.option, .command]) == [Shortcut(key: "C",title: "拷贝")])
    precondition(menus.applying(to: [], for: [.shift, .command]) == [Shortcut(key: "S", title: "另存为…")])
    precondition(menus.applying(to: [], for: .control) == [Shortcut(key: "J",title: "插入")])
    print("收藏持久化、上限、应用与场景隔离及菜单映射通过")

    for scale in [CGFloat(0.85), 1.0, 1.3] {
        for font in [CGFloat(0.9), 1.0, 1.3] {
            let style = StripAppearance(scale: scale, textScale: font, transparency: 0.3)
            style.save(to: defaults)
            precondition(StripAppearance.load(from: defaults) == style)
            for width in [CGFloat(390), 650, 840, 1024, 1250] {
                for count in [8,14] {
                    let info = StripContext(flags: .command, appName: "网格编辑", icon: nil,
                                            entries: Array(actual.prefix(count)), hasMore: count == 8)
                    let view = StripLayout(context: info, limit: width, appearance: style)
                    let bounds = NSRect(origin: .zero, size: view.size)
                    precondition(view.size.width <= width && !view.items.isEmpty)
                    if width >= 840 { precondition(view.items.count == count) }
                    for item in view.items {
                        precondition(bounds.contains(item.keyFrame.union(item.captionFrame)))
                    }
                }
            }
        }
    }
    print("字号、外观存储及不同宽度的紧凑和展开布局检查通过")
}
