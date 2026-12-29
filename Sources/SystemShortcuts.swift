import AppKit

/// A read-only snapshot of known system shortcut overrides. macOS only stores
/// differences in many profiles. Missing records must leave the app's list alone.
struct SystemShortcuts {
    private struct Binding: Equatable {
        let flags: Modifiers
        let item: Shortcut

        init(_ flags: Modifiers, _ key: String, _ title: String) {
            self.flags = flags
            item = Shortcut(key: key, title: title)
        }
    }

    private let removed: [Binding]
    private let added: [Binding]
    let customCount: Int

    init() {
        let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.symbolichotkeys")
        self.init(records: domain?["AppleSymbolicHotKeys"] as? [String: Any] ?? [:])
    }

    init(records: [String: Any]) {
        var removed: [Binding] = []
        var added: [Binding] = []
        // Preference IDs and their payload format aren't a published contract.
        // Restrict interpretation to known actions and standard keyboard records.
        for (id, original) in Self.defaults {
            guard let record = records[String(id)] as? [String: Any],
                  let enabled = record["enabled"] as? Bool else { continue }
            if !enabled {
                removed.append(original)
                continue
            }
            // A record containing only "enabled = true" keeps the default.
            guard let value = record["value"] as? [String: Any],
                  value["type"] as? String == "standard",
                  let params = value["parameters"] as? [Int], params.count == 3,
                  (0...65535).contains(params[0]), (0...65535).contains(params[1]),
                  UInt32(exactly: params[2]) != nil else { continue }

            let flags = Modifiers(rawValue: UInt(params[2]))
            let chord = flags.intersection(.shortcutKeys)
            let key = Self.keyName(character: params[0], code: params[1])
            // A valid remap outside the strip's supported keys still invalidates
            // the old hint. Don't turn fn + letter into an ordinary letter.
            let extra = flags.subtracting(.shortcutKeys)
            let supportedExtras = extra.isEmpty || (Self.special[params[1]] != nil &&
                extra.isSubset(of: [.function, .numericPad]))
            guard let key, supportedExtras, !chord.isDisjoint(with: .primaryKeys) else {
                removed.append(original)
                continue
            }
            let replacement = Binding(chord, key, original.item.title)
            guard replacement != original else { continue }
            removed.append(original)
            added.append(replacement)
        }
        self.removed = removed
        self.added = added
        customCount = removed.count
    }

    func applying(to items: [Shortcut], for flags: Modifiers) -> [Shortcut] {
        let chord = flags.intersection(.shortcutKeys)
        let obsolete = removed.filter { $0.flags == chord }.map(\.item)
        var result: [Shortcut] = []
        var used = Set<String>()
        for binding in added where binding.flags == chord {
            let item = binding.item
            if used.insert(item.key).inserted {
                result.append(item)
            } else if let i = result.firstIndex(where: { $0.key == item.key }) {
                // Two explicit system assignments conflict. Don't guess which wins.
                result[i] = Shortcut(key: item.key, title: "系统快捷键冲突")
            }
        }
        for item in items {
            // A pinned presentation of an obsolete action is obsolete too.
            guard !obsolete.contains(where: { $0.key == item.key && $0.title == item.title }),
                  used.insert(item.key).inserted else { continue }
            result.append(item)
        }
        return result
    }

    // Keep keys/titles aligned with ShortcutCatalog so an unrelated app command
    // that happens to use an old system chord is never removed by mistake.
    private static let defaults: [(Int, Binding)] = [
        (28, Binding([.shift, .command], "3", "全屏截图")),
        (29, Binding([.control, .shift, .command], "3", "拷贝全屏截图")),
        (30, Binding([.shift, .command], "4", "选区截图")),
        (31, Binding([.control, .shift, .command], "4", "拷贝选区截图")),
        (184, Binding([.shift, .command], "5", "截屏与录屏")),
        (64, Binding(.command, "空格", "聚焦搜索")),
        (65, Binding([.option, .command], "空格", "访达搜索")),
        (60, Binding(.control, "空格", "切换输入法")),
        (61, Binding([.control, .option], "空格", "下一输入法")),
        (32, Binding(.control, "↑", "调度中心")),
        (33, Binding(.control, "↓", "应用窗口")),
        (79, Binding(.control, "←", "左侧桌面")),
        (81, Binding(.control, "→", "右侧桌面")),
        (7, Binding(.control, "F2", "聚焦菜单栏")),
        (8, Binding(.control, "F3", "聚焦程序坞")),
        (27, Binding(.command, "`", "切换窗口")),
        (50, Binding([.control, .command], "空格", "表情与符号")),
        (52, Binding([.option, .command], "D", "显隐程序坞")),
        (70, Binding([.control, .command], "D", "查询词义")),
        (157, Binding([.control, .command], "F", "切换全屏")),
        (162, Binding([.option, .command], "F5", "辅助功能"))
    ]

    private static let special: [Int: String] = [
        36: "↩", 48: "Tab", 49: "空格", 51: "⌫", 53: "Esc",
        114: "Help", 115: "Home", 116: "PgUp", 117: "⌦", 119: "End", 121: "PgDn",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17",
        79: "F18", 80: "F19", 90: "F20"
    ]
    private static let ansi: [Int: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C",
        9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[",
        34: "I", 35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\",
        43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`"
    ]

    private static func keyName(character: Int, code: Int) -> String? {
        if let key = special[code] { return key }
        guard let fallback = ansi[code] else { return nil }
        // A saved printable character reflects the layout used at assignment.
        if (33...126).contains(character), let scalar = UnicodeScalar(character) {
            return String(scalar).uppercased()
        }
        return fallback
    }
}
