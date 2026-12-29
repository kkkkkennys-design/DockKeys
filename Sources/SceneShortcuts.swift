import AppKit

/// Resolve editor-specific defaults before applying custom menu and system bindings.
/// An unrecognized app or stale scene selection must never change another app's keys.
enum ShortcutScene: String, CaseIterable {
    case general, object, mesh, sculpt, studio, script, web, text

    var title: String {
        switch self {
        case .general: return "综合"
        case .object: return "物体模式"
        case .mesh: return "网格编辑"
        case .sculpt: return "雕刻模式"
        case .studio: return "场景编辑"
        case .script: return "脚本编辑"
        case .web: return "网页浏览"
        case .text: return "文字输入"
        }
    }

    static func choices(for bundleID: String?) -> [ShortcutScene] {
        switch bundleID?.lowercased() {
        case "org.blenderfoundation.blender": return [.object, .mesh, .sculpt]
        case "com.roblox.robloxstudio": return [.studio, .script]
        case "com.apple.safari", "com.apple.safaritechnologypreview": return [.web, .text]
        default: return []
        }
    }

    func applying(to base: [Shortcut], for flags: Modifiers, bundleID: String?) -> [Shortcut] {
        guard self != .general, Self.choices(for: bundleID).contains(self) else { return base }
        let chord = flags.intersection(.shortcutKeys)
        // Retain shared shortcuts and order. Do not truncate before the favorite pass.
        func merge(_ priority: [(String, String)], removing keys: Set<String> = []) -> [Shortcut] {
            var seen = keys
            let first = priority.map { Shortcut(key: $0.0, title: $0.1) }
            seen.formUnion(first.map(\.key))
            return first + base.filter { seen.insert($0.key).inserted }
        }

        switch (self, chord) {
        // Blender default 3D View keymaps. The macOS keymap adds Command
        // equivalents for most Control actions, except shortcuts such as Ctrl-W.
        case (.object, .control), (.object, .command):
            return merge([("A", "应用物体变换"), ("J", "合并物体"), ("P", "设置父级"),
                          ("B", "设置渲染框"), ("L", "关联数据"), ("G", "新建集合"),
                          ("C", "复制物体"), ("V", "粘贴物体")], removing: ["R"])
        case (.mesh, .control), (.mesh, .command):
            return merge([("B", "边倒角"), ("R", "网格环切"), ("L", "选择相连项"),
                          ("X", "融并所选"), ("T", "三角化面"), ("E", "边菜单"),
                          ("F", "面菜单"), ("V", "顶点菜单"), ("G", "顶点组菜单"),
                          ("P", "设置顶点父级")], removing: ["A", "J"])
        case (.sculpt, .control), (.sculpt, .command):
            var brush = [("拖移", "反向笔刷"), ("I", "反转遮罩"), ("X", "填充颜色")]
            if chord == .control { brush.append(("W", "扩展面组")) }
            // Ctrl-R depends on dynamic topology. Do not suggest a mesh loop cut.
            return merge(brush, removing: ["A", "B", "J", "P", "R", "M"])
        case (.object, .option):
            return merge([("D", "关联复制物体"), ("G", "重置物体位置"), ("R", "重置物体旋转"),
                          ("S", "重置物体缩放"), ("P", "清空父级"), ("H", "显示隐藏项"),
                          ("Z", "切换透显"), ("B", "视图裁剪")], removing: ["E", "N"])
        case (.mesh, .option):
            return merge([("E", "网格挤出菜单"), ("N", "网格法线菜单"), ("S", "沿法线缩放"),
                          ("J", "三角转四边面"), ("F", "填充"), ("点按", "选择循环边"),
                          ("H", "显示隐藏项"), ("Z", "切换透显")], removing: ["D", "G", "R", "P"])
        case (.sculpt, .option):
            return merge([("拖移", "绘制遮罩"), ("M", "清除遮罩"), ("H", "全部显示"),
                          ("A", "自动遮罩菜单"), ("W", "面组菜单"), ("E", "笔触方式"),
                          ("1", "降低细分级别"), ("2", "提高细分级别")],
                         removing: ["D", "G", "R", "P", "N", "S", "Z"])
        case (.object, [.control, .shift]), (.object, [.command, .shift]):
            return merge([], removing: ["B", "N", "R"])
        case (.mesh, [.control, .shift]), (.mesh, [.command, .shift]):
            return merge([("B", "顶点倒角"), ("R", "偏移循环边"), ("N", "法线朝内"),
                          ("M", "镜像选择")])
        case (.sculpt, [.control, .shift]), (.sculpt, [.command, .shift]):
            return merge([("X", "采样合并颜色")], removing: ["B", "N", "R"])
        case (.object, [.option, .shift]):
            return merge([], removing: ["S"])
        case (.sculpt, [.option, .shift]):
            return merge([("A", "按法线扩展遮罩"), ("W", "扩展面组")], removing: ["S"])
        case (.sculpt, [.control, .option]), (.sculpt, [.command, .option]):
            return merge([("拖移", "擦除遮罩"), ("W", "收缩面组")])

        // Roblox Creator Hub, Studio > Explorer and Script Editor.
        case (.studio, .command):
            return merge([("D", "创建对象副本"), ("G", "组合为模型"), ("I", "插入对象")],
                         removing: ["/", "F", "W"])
        case (.script, .command):
            return merge([("D", "下个匹配加光标"), ("U", "移除上个光标"), ("/", "切换注释"),
                          ("F", "脚本查找"), ("点按", "跳到声明")], removing: ["G", "I"])
        case (.studio, .option):
            return merge([], removing: ["F", "↑", "↓", "点按", "拖移"])
        case (.script, .option):
            return merge([("↑", "上移代码行"), ("↓", "下移代码行"), ("F", "筛选脚本函数"),
                          ("点按", "增减光标"), ("拖移", "调整多光标"), ("\\", "代码建议")])
        case (.studio, [.command, .shift]):
            return merge([], removing: ["T", "K", "E"])
        case (.script, [.command, .shift]):
            return merge([("F", "全局查找"), ("K", "删除代码行"), ("E", "折叠全部代码")],
                         removing: ["X", "P", "V"])
        case (.studio, [.command, .option]):
            return merge([], removing: ["K", "↑", "↓"])
        case (.script, [.command, .option]):
            return merge([], removing: ["G"])
        case (.studio, [.option, .shift]):
            return merge([], removing: ["F", "L", "I", "拖移"])
        case (.studio, .control), (.script, .control), (.web, .control):
            // Cocoa text editing commands don't apply to a viewport or a web page.
            return merge([], removing: ["A", "E", "D", "H", "K", "T"])

        // Safari and macOS standard text controls.
        case (.web, .command):
            return merge([("L", "地址栏"), ("T", "新建标签页"), ("W", "关闭标签页"),
                          ("R", "刷新网页"), ("[", "后退"), ("]", "前进"),
                          ("↑", "网页顶部"), ("↓", "网页底部"), ("点按", "新标签打开"),
                          ("F", "页内查找"), ("Y", "历史记录")], removing: ["V"])
        case (.web, .option):
            return merge([], removing: ["←", "→", "⌫"])
        case (.web, [.option, .shift]):
            return merge([], removing: ["←", "→", "↑", "↓"])
        case (.web, [.command, .shift]):
            return merge([("T", "恢复标签页"), ("[", "上一标签页"), ("]", "下一标签页"),
                          ("点按", "打开并切换")])
        case (.web, [.option, .shift, .command]):
            return merge([], removing: ["V"])
        case (.text, .command):
            return merge([("A", "全选"), ("C", "拷贝"), ("V", "粘贴"), ("X", "剪切"),
                          ("Z", "撤销"), ("←", "移至行首"), ("→", "移至行尾"),
                          ("↑", "移至文首"), ("↓", "移至文末"), ("⌫", "删除至行首")],
                         removing: ["T", "W", "R", "[", "]", "D", "N", "9"])
        case (.text, .option):
            return merge([("←", "上一词首"), ("→", "下一词尾"), ("⌫", "删除左侧词"),
                          ("↑", "移至段首"), ("↓", "移至段尾")], removing: ["点按"])
        case (.text, .control):
            return merge([("A", "移至行首"), ("E", "移至行尾"), ("D", "删除右侧字符"),
                          ("H", "删除左侧字符"), ("K", "剪切至段尾"), ("T", "交换字符")])
        case (.text, [.command, .shift]):
            return merge([("Z", "重做"), ("←", "选至行首"), ("→", "选至行尾"),
                          ("↑", "选至文首"), ("↓", "选至文末")],
                         removing: ["T", "N", "[", "]", "R", "D", "\\", "H"])
        default: return base
        }
    }
}
