import AppKit

/// Keep a pin attached to its command as well as the key. When a binding is
/// reassigned its replacement must not silently inherit someone else's star.
final class FavoriteStore {
    private let defaults: UserDefaults
    private let storageKey = "favorites.v1"
    private var pins: [String:[String]]
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pins = defaults.dictionary(forKey: storageKey) as? [String:[String]] ?? [:]
    }

    private func scope(_ bundleID: String?, _ flags: Modifiers) -> String {
        (bundleID?.lowercased() ?? "general") + "|" + String(flags.intersection(.shortcutKeys).rawValue)
    }

    private func id(_ item: Shortcut) -> String { item.key + "\u{1f}" + item.title }

    func ordered(_ items: [Shortcut], for flags: Modifiers, bundleID: String?) -> [Shortcut] {
        let stars = pins[scope(bundleID, flags)] ?? []
        guard !stars.isEmpty else { return items }
        let pinned: [Shortcut] = stars.compactMap { token in
            guard var match = items.first(where: { id($0) == token }) else { return nil }
            match.isFavorite = true
            return match
        }
        return pinned + items.filter { !stars.contains(id($0)) }
    }

    func toggle(_ item: Shortcut, in available: [Shortcut], for flags: Modifiers, bundleID: String?) {
        let group = scope(bundleID, flags)
        let allowed = Set(available.map(id))
        let key = id(item)
        guard allowed.contains(key) else { return }
        var list = (pins[group] ?? []).filter(allowed.contains)
        if let old = list.firstIndex(of: key) {
            list.remove(at: old)
        } else {
            guard list.count < 8 else { return }
            list.append(key)
        }
        pins[group] = list.isEmpty ? nil : list
        if pins.isEmpty { defaults.removeObject(forKey: storageKey) }
        else { defaults.set(pins, forKey: storageKey) }
    }
}

/// User-defined macOS menu shortcuts, as distinct from an application's
/// private key bindings. Only read NSUserKeyEquivalents, never menu contents.
struct MenuBindings {
    struct Binding {
        let flags: Modifiers
        let key: String
        let title: String
    }

    let bindings: [Binding]

    init(bundleID: String?) {
        func dictionary(_ domain: CFString) -> [String:String] {
            (CFPreferencesCopyValue("NSUserKeyEquivalents" as CFString, domain,
                                   kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String:String]) ?? [:]
        }
        let local = bundleID.map { dictionary($0 as CFString) } ?? [:]
        self.init(global: dictionary(kCFPreferencesAnyApplication), local: local)
    }

    init(global: [String:String], local: [String:String]) {
        var parsed: [Binding] = []
        for map in [local, global.filter({ local[$0.key] == nil })] {
            for name in map.keys.sorted() {
                guard let encoded = map[name], let last = encoded.last else { continue }
                var mods: Modifiers = []
                let prefix = encoded.dropLast()
                guard prefix.allSatisfy({ "@~^$".contains($0) }) else { continue }
                if prefix.contains("@") { mods.insert(.command) }
                if prefix.contains("~") { mods.insert(.option) }
                if prefix.contains("^") { mods.insert(.control) }
                if prefix.contains("$") || last.isUppercase { mods.insert(.shift) }
                guard !mods.isDisjoint(with: .primaryKeys), let key = Self.label(last) else { continue }
                let title = (name.split(separator: "\u{1b}").last.map(String.init) ?? name)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty, !parsed.contains(where: { $0.flags == mods && $0.key == key }) else { continue }
                parsed.append(Binding(flags: mods, key: key, title: title))
            }
        }
        bindings = parsed
    }

    private static func label(_ char: Character) -> String? {
        switch char {
        case " ": return "空格"
        case "\t": return "Tab"
        case "\r", "\n": return "↩"
        case "\u{8}", "\u{7f}": return "⌫"
        case "\u{1b}": return "Esc"
        case "\u{f700}": return "↑"
        case "\u{f701}": return "↓"
        case "\u{f702}": return "←"
        case "\u{f703}": return "→"
        case "\u{f704}"..."\u{f716}": return "F" + String(char.unicodeScalars.first!.value - 0xf704 + 1)
        default:
            guard let scalar = char.unicodeScalars.first, scalar.value >= 32, scalar.value < 0xf700 else { return nil }
            return String(char).uppercased()
        }
    }

    func applying(to base: [Shortcut], for flags: Modifiers) -> [Shortcut] {
        guard !bindings.isEmpty else { return base }
        func clean(_ title: String) -> String {
            title.trimmingCharacters(in: CharacterSet(charactersIn: "…. "))
        }
        let added = bindings.filter { $0.flags == flags }.map {
            Shortcut(key: $0.key, title: $0.title)
        }
        let remaining = base.filter { old in
            !added.contains(where: { $0.key == old.key }) &&
            !bindings.contains(where: { clean($0.title) == clean(old.title) })
        }
        return added + remaining
    }
}

final class ShortcutLibrary {
    private let favorites: FavoriteStore
    private let custom: CustomBindings
    private(set) var system: SystemShortcuts
    private var cache: [String: MenuBindings] = [:]
    private var refreshed = ProcessInfo.processInfo.systemUptime

    init(favorites: FavoriteStore = FavoriteStore(), system: SystemShortcuts = SystemShortcuts(),
         custom: CustomBindings = .shared) {
        self.custom = custom
        self.favorites = favorites
        self.system = system
    }

    func refresh(force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - refreshed > 4 else { return }
        system = SystemShortcuts()
        cache.removeAll(keepingCapacity: true)
        refreshed = now
    }

    func profile(_ id: String?) -> String? {
        guard let id else { return nil }
        if ShortcutCatalog.hasProfile(id) || CreativeKeys.entries(for: .command, bundleID: id) != nil { return id }
        return nil
    }

    private func pinScope(_ id: String?, _ scene: ShortcutScene) -> String? {
        guard let app = profile(id) else { return nil }
        return scene == .general ? app : app + ":" + scene.rawValue
    }

    func entries(_ id: String?, _ flags: Modifiers, scene: ShortcutScene = .general) -> [Shortcut] {
        let scope = profile(id)
        let key = id ?? "general"
        if cache[key] == nil { cache[key] = MenuBindings(bundleID: id) }
        let base = Suggestions.all(for: flags, bundleID: id)
        let local = scene.applying(to: base, for: flags, bundleID: id)
        let app = cache[key]?.applying(to: local, for: flags) ?? local
        let resolved = system.applying(to: app, for: flags)
        let merged = custom.applying(to: resolved, for: flags, bundleID: scope, scene: scene)
        return favorites.ordered(merged, for: flags, bundleID: pinScope(id, scene))
    }

    func toggle(_ id: String?, _ flags: Modifiers, _ shortcut: Shortcut, scene: ShortcutScene = .general) {
        favorites.toggle(shortcut, in: entries(id, flags, scene: scene), for: flags, bundleID: pinScope(id, scene))
    }
}
