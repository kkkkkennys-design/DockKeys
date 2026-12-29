import AppKit

func runSystemCases() {
    let capture: Modifiers = [.command, .shift]
    let copy: Modifiers = [.control, .command, .shift]
    let clip = Shortcut(key: "A", title: "拷贝选区截图")
    let old = Shortcut(key: "4", title: clip.title)
    let search = Shortcut(key: "空格", title: "聚焦搜索")
    let settings = Shortcut(key: ",", title: "应用设置")
    func record(_ char: Int, _ code: Int, _ flags: Modifiers) -> [String: Any] {
        ["enabled": true, "value": ["type": "standard",
                                   "parameters": [char, code, Int(flags.rawValue)]] as [String: Any]]
    }
    func base(_ flags: Modifiers) -> [Shortcut] {
        ShortcutCatalog.entries(for: flags, bundleID: "com.apple.Safari")
    }

    let defaults = SystemShortcuts(records: [
        "64": record(65535, 49, .command), "79": ["enabled": true],
        "32": record(65535, 126, [.control, .function, .numericPad]),
        "999": record(65, 0, .command), "28": ["enabled": true, "value": ["parameters": [1]]]
    ])
    precondition(defaults.customCount == 0)
    precondition(defaults.applying(to: base(capture), for: capture) == base(capture))
    precondition(defaults.applying(to: base(.control), for: .control) == base(.control))

    let mapped = SystemShortcuts(records: ["31": record(97, 0, capture)])
    let original = base(capture)
    precondition(mapped.customCount == 1)
    precondition(mapped.applying(to: original, for: capture) == [clip] + original)
    precondition(mapped.applying(to: base(copy), for: copy) == base(copy).filter { $0 != old })
    let appAction = Shortcut(key: "4", title: "应用操作")
    precondition(mapped.applying(to: [appAction], for: copy) == [appAction])
    let longList = (0...20).map { Shortcut(key: String($0), title: "动作") }
    precondition(mapped.applying(to: longList, for: capture) == [clip] + longList)
    let conflict = Shortcut(key: "A", title: "原应用操作")
    precondition(mapped.applying(to: [conflict, settings, settings], for: capture) == [clip, settings])

    let changes = SystemShortcuts(records: [
        "64": ["enabled": false], "60": record(65535, 123, [.control, .option]),
        "32": record(65535, 96, [.command, .function]), "31": record(65535, 65535, []),
        "61": record(65535, 0, [.function, .option])
    ])
    precondition(changes.customCount == 5)
    precondition(changes.applying(to: [search, settings], for: .command) ==
                 [Shortcut(key: "F5", title: "调度中心"), settings])
    precondition(changes.applying(to: base([.control, .option]), for: [.control, .option]) ==
                 [Shortcut(key: "←", title: "切换输入法")])
    precondition(!changes.applying(to: base(.control), for: .control).contains { ["↑", "空格"].contains($0.key) })
    precondition(changes.applying(to: [old], for: copy).isEmpty)
    precondition(changes.applying(to: [], for: .option).isEmpty)
    let overlap = SystemShortcuts(records: ["31": record(97, 0, capture), "64": record(97, 0, capture)])
    precondition(overlap.applying(to: [conflict], for: capture) ==
                 [Shortcut(key: "A", title: "系统快捷键冲突")])
    print("系统快捷键改键、禁用、去重、冲突、未知键及顺序检查通过")
}
