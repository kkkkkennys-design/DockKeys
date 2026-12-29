import AppKit

/// Default Mac keymaps. A bundle ID identifies the app, not the active editor or mode.
enum CreativeKeys {
    static func entries(for flags: NSEvent.ModifierFlags, bundleID: String?) -> [Shortcut]? {
        let modifiers = flags.intersection([.command, .control, .option, .shift])
        switch bundleID?.lowercased() {
        case "org.blenderfoundation.blender":
            return blender(modifiers)
        case "com.roblox.robloxstudio":
            return studio(modifiers)
        default:
            return nil
        }
    }

    // Blender 5.3, presets/keyconfig/keymap_data/blender_default.py and
    // bl_keymap_utils/platform_helpers.py. macOS adds Cmd equivalents except
    // for reserved keys, including Ctrl-Tab, Ctrl-Space and Ctrl-Alt-Q.
    private static func blender(_ flags: NSEvent.ModifierFlags) -> [Shortcut] {
        switch flags {
        case .command, .control:
            var items = [
                Shortcut(key: "S", title: "保存"),
                Shortcut(key: "Z", title: "撤销"),
                Shortcut(key: "O", title: "打开文件"),
                Shortcut(key: "N", title: "新建"),
                Shortcut(key: "A", title: "应用物体变换"),
                Shortcut(key: "J", title: "合并物体"),
                Shortcut(key: "I", title: "反选"),
                Shortcut(key: "P", title: "设置父级"),
                Shortcut(key: "R", title: "网格环切"),
                Shortcut(key: "B", title: "网格倒角"),
                Shortcut(key: "F2", title: "批量重命名"),
                Shortcut(key: "F12", title: "渲染动画")
            ]
            if flags == .control {
                items += [
                    Shortcut(key: "Tab", title: "模式切换"),
                    Shortcut(key: "M", title: "镜像")
                ]
            } else {
                items += [
                    Shortcut(key: ",", title: "偏好设置"),
                    Shortcut(key: "Q", title: "退出")
                ]
            }
            return items
        case .option:
            return [
                Shortcut(key: "Z", title: "透视模式"),
                Shortcut(key: "H", title: "显示隐藏项"),
                Shortcut(key: "A", title: "取消全选"),
                Shortcut(key: "D", title: "关联复制物体"),
                Shortcut(key: "G", title: "重置物体位置"),
                Shortcut(key: "R", title: "重置物体旋转"),
                Shortcut(key: "S", title: "重置物体缩放"),
                Shortcut(key: "P", title: "清空父级"),
                Shortcut(key: "E", title: "网格挤出菜单"),
                Shortcut(key: "N", title: "网格法线菜单")
            ]
        case [.command, .shift], [.control, .shift]:
            return [
                Shortcut(key: "S", title: "另存为"),
                Shortcut(key: "Z", title: "重做"),
                Shortcut(key: "O", title: "打开最近文件"),
                Shortcut(key: "B", title: "顶点倒角"),
                Shortcut(key: "N", title: "法线朝内"),
                Shortcut(key: "R", title: "偏移循环边")
            ]
        case [.option, .shift]:
            return [
                Shortcut(key: "Z", title: "切换叠加层"),
                Shortcut(key: "S", title: "网格球形化")
            ]
        case [.command, .option], [.control, .option]:
            var items = [
                Shortcut(key: "S", title: "增量保存"),
                Shortcut(key: "B", title: "清除渲染框")
            ]
            if flags.contains(.control) {
                items.append(Shortcut(key: "Q", title: "四格视图"))
            }
            return items
        default:
            return []
        }
    }

    // Roblox Creator Hub, Studio → Explorer, Properties, Script Editor, Overview.
    private static func studio(_ flags: NSEvent.ModifierFlags) -> [Shortcut] {
        switch flags {
        case .command:
            return [
                Shortcut(key: "D", title: "对象副本/多光标"),
                Shortcut(key: "G", title: "组合为模型"),
                Shortcut(key: "I", title: "插入对象"),
                Shortcut(key: "9", title: "聚焦命令栏"),
                Shortcut(key: "P", title: "快速打开"),
                Shortcut(key: "/", title: "切换注释"),
                Shortcut(key: "Z", title: "撤销"),
                Shortcut(key: "C", title: "复制"),
                Shortcut(key: "V", title: "粘贴"),
                Shortcut(key: "F", title: "脚本查找"),
                Shortcut(key: "A", title: "全选"),
                Shortcut(key: "W", title: "关闭脚本")
            ]
        case .option:
            return [
                Shortcut(key: "S", title: "工作室设置"),
                Shortcut(key: "F", title: "筛选脚本函数"),
                Shortcut(key: "↑", title: "上移代码行"),
                Shortcut(key: "↓", title: "下移代码行"),
                Shortcut(key: "点按", title: "增减光标"),
                Shortcut(key: "拖移", title: "调整多光标")
            ]
        case [.command, .shift]:
            return [
                Shortcut(key: "X", title: "搜索实例"),
                Shortcut(key: "P", title: "筛选属性"),
                Shortcut(key: "V", title: "粘贴到选中项"),
                Shortcut(key: "Z", title: "重做"),
                Shortcut(key: "F", title: "全局查找"),
                Shortcut(key: "T", title: "重新打开脚本"),
                Shortcut(key: "K", title: "删除代码行"),
                Shortcut(key: "E", title: "折叠全部代码")
            ]
        case [.command, .option]:
            return [
                Shortcut(key: "G", title: "组合为文件夹"),
                Shortcut(key: "K", title: "定位脚本"),
                Shortcut(key: "↑", title: "上方添加光标"),
                Shortcut(key: "↓", title: "下方添加光标")
            ]
        case [.option, .shift]:
            return [
                Shortcut(key: "F", title: "格式化选区"),
                Shortcut(key: "L", title: "多选匹配项"),
                Shortcut(key: "I", title: "逐行拆分选区"),
                Shortcut(key: "拖移", title: "列选代码")
            ]
        default:
            return []
        }
    }
}
