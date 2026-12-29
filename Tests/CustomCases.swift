import AppKit

func runCustomCases() {
    let suite = "DockKeys.Tests.Custom." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = CustomBindings(defaults: defaults)
    let app = "org.blenderfoundation.blender"
    let builtIn = Shortcut(key: "R", title: "网格环切")
    let base = [builtIn, Shortcut(key: "空格", title: "聚焦搜索")]

    func expect(_ expected: CustomBindings.Problem, _ operation: () throws -> Void) {
        do {
            try operation()
            preconditionFailure("Expected \(expected)")
        } catch {
            precondition((error as? CustomBindings.Problem) == expected, "\(error)")
        }
    }

    do {
        // Validating an unsaved draft, then cancelling it, must have no side effects.
        _ = try store.validate(title: "草稿", key: "K", flags: .command, bundleID: app,
                               scene: .mesh, available: base)
        precondition(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
        let first = try store.save(title: "  插入关键帧  ", key: "k", flags: [.command, .capsLock],
                                   bundleID: app, scene: .mesh, available: base)
        precondition(first.title == "插入关键帧" && first.key == "K" && first.flags == .command)
        let reloaded = CustomBindings(defaults: defaults)
        precondition(reloaded.bindings(for: .command, bundleID: app.uppercased(), scene: .mesh) == [first])
        precondition(reloaded.bindings(for: .command, bundleID: app, scene: .object).isEmpty)
        precondition(reloaded.bindings(for: .command, bundleID: app).isEmpty)
        precondition(reloaded.bindings(for: .command, bundleID: nil).isEmpty)
        precondition(reloaded.bindings(for: .option, bundleID: app, scene: .mesh).isEmpty)
        let active = store.applying(to: base, for: .command, bundleID: app, scene: .mesh)
        precondition(active.map(\.key) == ["K", "R", "空格"])

        // Detect conflicts with both native bindings and existing manual entries.
        for (key, action) in [("r", "网格环切"), ("Space", "聚焦搜索"), ("K", "插入关键帧")] {
            expect(.occupied(action)) {
                try store.save(title: "冲突", key: key, flags: .command, bundleID: app,
                               scene: .mesh, available: base)
            }
        }
        let system = Shortcut(key: "K", title: "系统新快捷键")
        precondition(store.applying(to: [system], for: .command, bundleID: app, scene: .mesh) == [system])
        precondition(store.applying(to: base, for: .command, bundleID: app, scene: .mesh) == active)
        expect(.occupied(builtIn.title)) {
            try store.save(title: "覆盖", key: "R", flags: .command, bundleID: app,
                           scene: .mesh, replacing: first, available: active)
        }
        let renamed = try store.save(title: "新名称", key: "K", flags: .command, bundleID: app,
                                     scene: .mesh, replacing: first, available: active)
        let edited = try store.save(title: "改键", key: "tab", flags: .option, bundleID: app,
                                    scene: .mesh, replacing: renamed, available: [])
        precondition(edited.id == first.id && edited.key == "Tab")
        precondition(store.bindings(for: .command, bundleID: app, scene: .mesh).isEmpty)
        expect(.stale) {
            try store.save(title: "过期", key: "Z", flags: .command, bundleID: app,
                           scene: .mesh, replacing: first, available: [])
        }
        store.remove(first)
        precondition(store.bindings(for: .option, bundleID: app, scene: .mesh) == [edited])
        store.remove(edited)
        let restored = try store.save(title: edited.title, key: edited.key, flags: edited.flags,
                                      bundleID: app, scene: .mesh, available: [])
        store.remove(restored)
        let generic = try store.save(title: "通用提示", key: "F20", flags: .command, bundleID: nil, available: [])
        precondition(store.applying(to: [], for: .command, bundleID: app).isEmpty)
        store.remove(generic)

        expect(.invalidKey) {
            try store.save(title: "无效", key: "Cmd+S", flags: .command, bundleID: nil, available: [])
        }
        expect(.invalidFlags) {
            try store.save(title: "无效", key: "S", flags: .shift, bundleID: nil, available: [])
        }
        expect(.invalidTitle) {
            try store.save(title: "   ", key: "S", flags: .command, bundleID: nil, available: [])
        }
        precondition(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
    } catch {
        preconditionFailure("Unexpected binding error: \(error)")
    }

    let context = "Blender · 网格编辑"
    for term in ["Blender 环切", "网格", "R", "command+r", "⌘ R", "blender ⌘R", "CMD"] {
        precondition(ShortcutQuery(term).matches(builtIn, chord: .command, context: context), term)
    }
    for term in ["Roblox", "C", "ctrl+r", "⇧⌘R", "⌥"] {
        precondition(!ShortcutQuery(term).matches(builtIn, chord: .command, context: context), term)
    }
    for term in ["⌘⇧R", "shift+cmd+R", "Cmd + Shift + R"] {
        precondition(ShortcutQuery(term).matches(builtIn, chord: [.shift, .command], context: context), term)
    }
    print("自定义提示的增删改、取消、持久化、场景隔离、冲突保护与搜索测试通过")
}
