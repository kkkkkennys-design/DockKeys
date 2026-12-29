import AppKit

enum Suggestions {
    static func entries(for flags: Modifiers, bundleID: String?) -> [Shortcut] {
        Array(all(for: flags, bundleID: bundleID).prefix(14))
    }

    static func all(for flags: Modifiers, bundleID: String?) -> [Shortcut] {
        let defaults = ShortcutCatalog.entries(for: flags, bundleID: bundleID)
        guard let special = CreativeKeys.entries(for: flags, bundleID: bundleID) else { return defaults }
        let global: [Shortcut]
        switch flags {
        case .control: global = Array(defaults.prefix(6))
        case .command: global = Array(defaults.suffix(6))
        case .option: global = Array(defaults.suffix(2))
        case [.command, .shift]: global = Array(defaults.prefix(3))
        case [.command, .option], [.control, .option], [.control, .command, .shift]: global = defaults
        case [.control, .command]: global = Array(defaults.prefix(3))
        case [.option, .shift]: global = Array(defaults.prefix(2))
        default: global = []
        }
        return special + global.filter { item in !special.contains(where: { $0.key == item.key }) }
    }
}
