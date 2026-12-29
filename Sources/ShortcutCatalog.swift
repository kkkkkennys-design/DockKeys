import AppKit

/// The modifier chord is displayed once by the panel. Only the final key goes here.
struct Shortcut: Equatable {
    let key: String
    let title: String
    var isFavorite: Bool = false
}

enum ShortcutCatalog {
    private typealias Items = [(String, String)]

    private enum App {
        case finder, safari, chromium, firefox, text, code, terminal, codex, other

        init(_ bundleID: String?) {
            switch bundleID?.lowercased() {
            case "com.apple.finder": self = .finder
            case "com.apple.safari", "com.apple.safaritechnologypreview": self = .safari
            case "com.google.chrome", "com.google.chrome.beta", "com.google.chrome.canary",
                 "org.chromium.chromium", "com.microsoft.edgemac", "com.brave.browser":
                self = .chromium
            case "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition": self = .firefox
            case "com.apple.textedit", "com.apple.pages", "com.apple.iwork.pages": self = .text
            case "com.microsoft.vscode", "com.microsoft.vscodeinsiders": self = .code
            case "com.apple.terminal": self = .terminal
            case "com.openai.codex": self = .codex
            default: self = .other
            }
        }
    }

    static func hasProfile(_ bundleID: String?) -> Bool { App(bundleID) != .other }


    /// Static defaults, independent of menu or accessibility permissions.
    static func entries(for flags: NSEvent.ModifierFlags, bundleID: String?) -> [Shortcut] {
        let chord = flags.intersection([.command, .option, .control, .shift])
        let app = App(bundleID)
        var items: Items
        switch chord {
        case .command: items = command(app)
        case .option: items = option(app)
        case .control: items = control(app)
        case [.command, .shift]: items = commandShift(app)
        case [.command, .option]: items = commandOption(app)
        case [.command, .control]:
            items = [("空格", "表情与符号"), ("F", "切换全屏"), ("Q", "锁定屏幕")]
            switch app {
            case .finder:
                items += [("N", "新建并移入"), ("T", "添加到边栏"), ("A", "制作替身"), ("S", "切换边栏")]
            case .safari: items += [("1", "书签边栏"), ("2", "阅读列表")]
            case .terminal: items += [("V", "粘贴转义文本")]
            default: items += [("D", "查询词义")]
            }
        case [.option, .shift]:
            items = [("音量", "微调音量"), ("亮度", "微调亮度")]
            if app == .code {
                items = [("F", "格式化文档"), ("↑", "向上复制行"), ("↓", "向下复制行"),
                         ("A", "块注释"), ("I", "行尾加光标")] + items
            } else if app != .finder && app != .terminal {
                items += [("←", "向左选词"), ("→", "向右选词"), ("↑", "选至段首"), ("↓", "选至段尾")]
            }
        case [.control, .shift]:
            switch app {
            case .safari, .chromium, .firefox, .terminal: items = [("Tab", "上一标签页")]
            case .codex: items = [("Tab", "上一标签页")]
            case .code: items = [("Tab", "上一编辑器"), ("G", "源代码管理"), ("-", "前进")]
            default: items = [("Tab", "上一组控件")]
            }
        case [.control, .option]: items = [("空格", "下一输入法")]
        case [.control, .shift, .command]:
            items = [("3", "拷贝全屏截图"), ("4", "拷贝选区截图")]
            if app == .finder { items += [("T", "添加到程序坞")] }
            if app == .code { items += [("←", "缩小选区"), ("→", "扩大选区")] }
        case [.option, .shift, .command]:
            switch app {
            case .finder: items = []
            case .terminal: items = [("C", "拷贝纯文本"), ("M", "命名书签")]
            case .code: items = [("↑", "向上列选"), ("↓", "向下列选"), ("←", "向左列选"), ("→", "向右列选")]
            case .codex: items = []
            default: items = [("V", "粘贴匹配样式")]
            }
        default: items = []
        }
        // A favorite may be outside the strip's first 14 suggestions.
        var used = Set<String>()
        return items.filter { used.insert($0.0).inserted }.map { Shortcut(key: $0.0, title: $0.1) }
    }

    private static func command(_ app: App) -> Items {
        let common: Items = [("Tab", "切换应用"), ("空格", "聚焦搜索"), ("`", "切换窗口"),
                             (",", "应用设置"), ("H", "隐藏应用"), ("Q", "退出应用")]
        let clipboard: Items = [("C", "拷贝"), ("V", "粘贴")]
        var items: Items
        switch app {
        case .finder:
            items = [("N", "新建窗口"), ("T", "新建标签页"), ("↑", "上级文件夹"), ("↓", "打开所选"),
                     ("I", "显示简介"), ("D", "创建副本"), ("⌫", "移到废纸篓"), ("F", "搜索文件"),
                     ("Y", "快速查看"), ("K", "连接服务器")] + clipboard
        case .safari, .chromium, .firefox:
            items = [("L", "地址栏"), ("T", "新建标签页"), ("W", "关闭标签页"), ("R", "刷新网页"),
                     ("[", "后退"), ("]", "前进"), ("F", "页内查找"), ("D", "添加书签"),
                     ("N", "新建窗口"), ("9", "末尾标签页")] + clipboard
        case .text:
            items = [("S", "保存文稿"), ("Z", "撤销")] + clipboard
            items += [("X", "剪切"), ("A", "全选"), ("F", "查找"), ("B", "加粗"),
                      ("I", "斜体"), ("U", "下划线"), ("←", "移至行首"), ("→", "移至行尾")]
        case .code:
            items = [("P", "快速打开"), ("S", "保存文件"), ("/", "行注释"), ("D", "选中下一处"),
                     ("B", "切换边栏"), (".", "快速修复"), ("\\", "拆分编辑器"), ("F", "查找"),
                     ("L", "选中当前行"), ("↩", "下方插入行")] + clipboard
        case .terminal:
            items = [("T", "新建标签页"), ("N", "新建窗口"), ("D", "拆分面板"), ("K", "清屏"),
                     ("↑", "上一标记"), ("↓", "下一标记"), ("F", "查找"), ("W", "关闭标签页")] + clipboard
        case .codex:
            items = [("N", "新聊天"), ("O", "打开文件夹"), ("/", "快捷键"), ("F", "查找"),
                     ("[", "后退"), ("]", "前进"), ("Z", "撤销"), ("A", "全选")] + clipboard
            items += [(",", "设置"), ("W", "关闭")]
        case .other:
            items = clipboard + [("X", "剪切"), ("Z", "撤销"), ("A", "全选"), ("F", "查找"),
                                 ("S", "保存"), ("W", "关闭窗口")]
        }
        return items + common
    }

    private static func option(_ app: App) -> Items {
        let settings: Items = [("音量", "声音设置"), ("亮度", "显示器设置")]
        let words: Items = [("←", "上一词首"), ("→", "下一词尾"), ("⌫", "删除左侧词")]
        switch app {
        case .finder:
            return [("拖移", "拷贝文件"), ("双击", "打开并关旧窗"), ("点按▸", "展开子文件夹")] + settings
        case .safari:
            return [("点按", "下载链接"), ("Tab", "聚焦下一项"), ("↑", "向上翻页"), ("↓", "向下翻页")] + words + settings
        case .chromium: return [("点按", "下载链接")] + words + settings
        case .code:
            return [("↑", "上移当前行"), ("↓", "下移当前行"), ("Z", "自动换行"),
                    ("点按", "添加光标"), ("F12", "查看定义")] + words + settings
        case .terminal:
            return [("←", "向左一词"), ("→", "向右一词"), ("拖移", "矩形选区")] + settings
        default: return words + settings
        }
    }

    private static func control(_ app: App) -> Items {
        let system: Items = [("↑", "调度中心"), ("↓", "应用窗口"), ("←", "左侧桌面"), ("→", "右侧桌面"),
                             ("空格", "切换输入法"), ("点按", "快捷菜单")]
        let text: Items = [("A", "移至行首"), ("E", "移至行尾"), ("D", "删除右侧字符"),
                           ("H", "删除左侧字符"), ("K", "剪切至段尾"), ("T", "交换字符")]
        switch app {
        case .finder: return system + [("F2", "聚焦菜单栏"), ("F3", "聚焦程序坞")]
        case .safari, .chromium, .firefox: return [("Tab", "下一标签页")] + system + text
        case .code: return [("G", "跳转到行"), ("Tab", "下一编辑器"), ("-", "返回")] + system
        case .codex: return [("`", "打开终端"), ("Tab", "下一标签页")] + system + text
        case .terminal:
            return [("C", "中断命令"), ("R", "搜索历史"), ("A", "移至行首"), ("E", "移至行尾"),
                    ("K", "删除至行尾"), ("W", "删除前一词"), ("Tab", "下一标签页")] + system
        default: return system + text
        }
    }

    private static func commandShift(_ app: App) -> Items {
        let capture: Items = [("3", "全屏截图"), ("4", "选区截图"), ("5", "截屏与录屏")]
        let select: Items = [("←", "选至行首"), ("→", "选至行尾"), ("↑", "选至文首"), ("↓", "选至文末")]
        switch app {
        case .finder:
            return [("N", "新建文件夹"), ("G", "前往文件夹"), ("D", "桌面"), ("H", "个人文件夹"),
                    ("O", "文稿"), ("U", "实用工具"), ("R", "隔空投送"), ("P", "预览面板")] + capture
        case .safari:
            return [("T", "恢复标签页"), ("N", "无痕窗口"), ("[", "上一标签页"), ("]", "下一标签页"),
                    ("R", "阅读器"), ("D", "加入阅读列表"), ("\\", "标签页概览"), ("H", "主页")] + capture
        case .chromium:
            return [("T", "恢复标签页"), ("N", "无痕窗口"), ("R", "强制刷新"), ("B", "切换书签栏"),
                    ("J", "下载内容"), ("W", "关闭窗口"), ("D", "收藏全部标签")] + capture
        case .firefox:
            return [("T", "恢复标签页"), ("P", "隐私窗口"), ("R", "强制刷新"), ("W", "关闭窗口"),
                    ("V", "粘贴纯文本")] + capture
        case .code:
            return [("P", "命令面板"), ("F", "全局查找"), ("H", "全局替换"), ("E", "资源管理器"),
                    ("X", "扩展"), ("L", "选中所有匹配"), ("T", "恢复编辑器"), ("S", "另存为")] + capture
        case .terminal:
            return [("D", "关闭拆分"), ("K", "远程连接"), ("I", "编辑标题"), ("T", "标签页栏"),
                    ("\\", "标签页概览"), ("W", "关闭窗口")] + capture
        case .codex:
            return [("N", "临时聊天"), ("V", "粘贴匹配样式"), ("S", "切换侧边栏"), ("E", "导航面板"),
                    ("[", "上一标签页"), ("]", "下一标签页"), ("Z", "重做")] + capture
        default: return capture + [("Z", "重做"), ("G", "查找上一处"), ("`", "上一窗口")] + select
        }
    }

    private static func commandOption(_ app: App) -> Items {
        let system: Items = [("Esc", "强制退出面板"), ("D", "显隐程序坞"), ("H", "隐藏其他应用"),
                             ("空格", "访达搜索"), ("M", "全部最小化"), ("F5", "辅助功能")]
        switch app {
        case .finder:
            return [("C", "拷贝路径"), ("V", "移动文件"), ("L", "下载文件夹"), ("P", "切换路径栏"),
                    ("T", "切换工具栏"), ("Y", "幻灯片预览"), ("I", "显示检查器"), ("W", "全部关闭")] + system
        case .safari:
            return [("L", "显示下载"), ("R", "从来源刷新"), ("B", "编辑书签"), ("T", "末尾新标签")] + system
        case .chromium:
            return [("←", "上一标签页"), ("→", "下一标签页"), ("I", "开发者工具"),
                    ("J", "控制台"), ("U", "网页源代码")] + system
        case .text: return [("C", "拷贝样式"), ("V", "粘贴样式")] + system
        case .code:
            return [("F", "替换"), ("S", "全部保存"), ("↑", "上方加光标"), ("↓", "下方加光标"),
                    ("[", "折叠代码"), ("]", "展开代码")] + system
        case .terminal:
            return [("↑", "上一书签"), ("↓", "下一书签"), ("U", "标为书签"), ("W", "关闭其他标签")] + system
        case .codex:
            return [("[", "上一侧栏项"), ("]", "下一侧栏项")] + system
        default: return system
        }
    }
}
