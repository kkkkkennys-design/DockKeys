import AppKit

/// Manually entered descriptions for DockKeys. This never registers or changes a keyboard shortcut.
final class CustomBindings {
    static let shared = CustomBindings()

    struct Binding: Codable, Equatable, Identifiable {
        let id: UUID
        let scope: String
        let mask: UInt
        let key: String
        let title: String

        var flags: Modifiers { Modifiers(rawValue: mask) }
    }

    enum Problem: Error, Equatable, LocalizedError {
        case invalidTitle, invalidKey, invalidFlags, stale, occupied(String)
        var errorDescription: String? {
            switch self {
            case .invalidTitle: return "请输入 1 至 32 个字符的功能名称。"
            case .invalidKey: return "请输入一个按键，例如 K、F5、Tab 或空格。"
            case .invalidFlags: return "请选择含 ⌘、⌥ 或 ⌃ 的组合键。"
            case .stale: return "这条提示已更改，请关闭编辑窗口后重试。"
            case .occupied(let title): return "这个组合键已用于“\(title)”，请换一个按键。"
            }
        }
    }

    private let defaults: UserDefaults
    private let storageKey = "customHints.v1"
    private var records: [Binding]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([Binding].self, from: data) {
            records = saved
        } else {
            records = []
        }
    }

    private func scope(_ bundleID: String?, _ scene: ShortcutScene) -> String {
        let id = bundleID?.lowercased() ?? ""
        return ShortcutScene.choices(for: bundleID).contains(scene) ? id + "|" + scene.rawValue : id
    }

    func bindings(for flags: Modifiers, bundleID: String?, scene: ShortcutScene = .general) -> [Binding] {
        let scope = scope(bundleID, scene)
        let mask = flags.intersection(.shortcutKeys).rawValue
        return records.filter { $0.scope == scope && $0.mask == mask }
    }

    /// The effective system and app bindings always win if a later remap causes a collision.
    func applying(to items: [Shortcut], for flags: Modifiers, bundleID: String?,
                  scene: ShortcutScene = .general) -> [Shortcut] {
        guard !records.isEmpty else { return items }
        let group = bindings(for: flags, bundleID: bundleID, scene: scene)
        guard !group.isEmpty else { return items }
        var occupied = Set(items.map { Self.canonicalKey($0.key) ?? $0.key })
        let additions = group.filter { occupied.insert($0.key).inserted }
        return additions.map { Shortcut(key: $0.key, title: $0.title) } + items
    }

    static func canonicalKey(_ input: String) -> String? {
        if input == " " { return "空格" }
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch key {
        case "SPACE", "SPACEBAR", "空格", "空格键", "␣": return "空格"
        case "TAB", "⇥", "制表": return "Tab"
        case "ESC", "ESCAPE", "⎋": return "Esc"
        case "RETURN", "ENTER", "回车", "换行", "⏎", "↵": return "↩"
        case "BACKSPACE", "DEL", "DELETE", "退格", "删除": return "⌫"
        case "FORWARDDELETE", "向前删除": return "⌦"
        case "LEFT", "左": return "←"
        case "RIGHT", "右": return "→"
        case "UP", "上": return "↑"
        case "DOWN", "下": return "↓"
        case "HOME": return "Home"
        case "END": return "End"
        case "PGUP", "PAGEUP": return "PgUp"
        case "PGDN", "PAGEDOWN": return "PgDn"
        case "HELP": return "Help"
        case "⌘", "⌥", "⌃", "⇧", "⇪": return nil
        default:
            if key.first == "F", let number = Int(key.dropFirst()), (1...20).contains(number) {
                return "F\(number)"
            }
            guard key.count == 1, key.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
            return key
        }
    }

    /// Validate both persisted custom entries and the caller's currently resolved list.
    func validate(title: String, key: String, flags: Modifiers, bundleID: String?,
                  scene: ShortcutScene = .general, replacing old: Binding? = nil, available: [Shortcut]) throws -> Binding {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...32).contains(trimmed.count), trimmed.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw Problem.invalidTitle
        }
        guard let key = Self.canonicalKey(key) else { throw Problem.invalidKey }
        let flags = flags.intersection(.shortcutKeys)
        guard !flags.isDisjoint(with: .primaryKeys) else { throw Problem.invalidFlags }
        let scope = scope(bundleID, scene)
        if let old, old.scope != scope || !records.contains(old) { throw Problem.stale }
        if let match = bindings(for: flags, bundleID: bundleID, scene: scene).first(where: { $0.id != old?.id && $0.key == key }) {
            throw Problem.occupied(match.title)
        }
        for item in available where (Self.canonicalKey(item.key) ?? item.key) == key {
            if let old, old.flags == flags, old.key == key, old.title == item.title { continue }
            throw Problem.occupied(item.title)
        }
        return Binding(id: old?.id ?? UUID(), scope: scope, mask: flags.rawValue, key: key, title: trimmed)
    }

    @discardableResult
    func save(title: String, key: String, flags: Modifiers, bundleID: String?,
              scene: ShortcutScene = .general, replacing old: Binding? = nil, available: [Shortcut]) throws -> Binding {
        let new = try validate(title: title, key: key, flags: flags, bundleID: bundleID,
                               scene: scene, replacing: old, available: available)
        if let index = records.firstIndex(where: { $0.id == new.id }) {
            records[index] = new
        } else {
            records.insert(new, at: 0)
        }
        persist()
        return new
    }

    func remove(_ binding: Binding) {
        guard let index = records.firstIndex(of: binding) else { return }
        records.remove(at: index)
        persist()
    }

    private func persist() {
        if records.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

/// Accept a key, a chord in either modifier order, a function name, or a mix
/// such as “Blender ⌃R”. A lone C must not match every entry named Command.
struct ShortcutQuery {
    private var modifiers: Modifiers = []
    private var key: String?
    private var words: [String] = []

    init(_ query: String) {
        let tokens = query.lowercased()
            .replacingOccurrences(of: "⌘", with: " cmd ")
            .replacingOccurrences(of: "⌥", with: " opt ")
            .replacingOccurrences(of: "⌃", with: " ctrl ")
            .replacingOccurrences(of: "⇧", with: " shift ")
            .split(whereSeparator: { $0.isWhitespace || $0 == "+" })
        for token in tokens {
            switch token {
            case "cmd", "command": modifiers.insert(.command)
            case "opt", "option", "alt": modifiers.insert(.option)
            case "ctrl", "control": modifiers.insert(.control)
            case "shift": modifiers.insert(.shift)
            default:
                if key == nil, token.first?.isASCII == true || ["←", "→", "↑", "↓", "↩", "⌫", "⌦", "空格"].contains(token),
                   let parsed = CustomBindings.canonicalKey(String(token)) {
                    key = parsed
                } else {
                    words.append(String(token))
                }
            }
        }
        if query.last == "+", key == nil { key = "+" }
    }

    func matches(_ item: Shortcut, chord: Modifiers, context: String) -> Bool {
        if let key {
            if !modifiers.isEmpty && modifiers != chord { return false }
            if key != (CustomBindings.canonicalKey(item.key) ?? item.key) { return false }
        } else if !modifiers.isSubset(of: chord) {
            return false
        }
        guard !words.isEmpty else { return true }
        let title = (context + " " + item.title + " " + item.key).lowercased()
        return words.allSatisfy { title.contains($0) }
    }
}
