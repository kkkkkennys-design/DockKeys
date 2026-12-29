import AppKit
import SwiftUI

/// The status item owns this controller. There is no separate application scene.
final class FavoritesWindow {
    private var controller: NSWindowController?

    func show(initialBundleID: String?, initialScene: ShortcutScene = .general,
              entries: @escaping (String?, Modifiers, ShortcutScene) -> [Shortcut],
              onToggle: @escaping (String?, Modifiers, Shortcut, ShortcutScene) -> Void) {
        let window: NSWindow
        if let existing = controller?.window {
            window = existing
        } else {
            window = FavoritesPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 615),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
            window.title = "快捷键与收藏"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 560, height: 420)
            window.center()
            controller = NSWindowController(window: window)
        }
        let view = FavoritesView(initialBundleID: initialBundleID, initialScene: initialScene, entries: entries, onToggle: onToggle)
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []
        let frame = window.frame
        window.contentViewController = host
        window.setFrame(frame, display: false)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

/// Menu-bar agents have no standard File/Edit menus to route these key equivalents.
private final class FavoritesPanel: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.shortcutKeys) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        let key = event.charactersIgnoringModifiers?.lowercased()
        if key == "w" {
            performClose(nil)
            return true
        }
        if let text = firstResponder as? NSTextView {
            switch key {
            case "a": text.selectAll(nil)
            case "c": text.copy(nil)
            case "x": text.cut(nil)
            case "v": text.paste(nil)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

// Use the property wrapper, since standalone Command Line Tools lack the State macro plugin.
private typealias FavoriteState<Value> = SwiftUI.State<Value>

private struct FavoritesView: View {
    private struct Profile: Identifiable {
        let id: String
        let title: String
        var bundleID: String? { id.isEmpty ? nil : id }
        let scene: ShortcutScene
        var scenes: [ShortcutScene] { [.general] + ShortcutScene.choices(for: bundleID) }
        var displayName: String { scenes.count > 1 ? title + " · " + scene.title : title }

        init(_ id: String, _ title: String, scene: ShortcutScene = .general) {
            self.id = id
            self.title = title
            self.scene = ShortcutScene.choices(for: id).contains(scene) ? scene : .general
        }

        func inScene(_ scene: ShortcutScene) -> Profile { Profile(id, title, scene: scene) }
    }

    private let profiles: [Profile]
    private let combinations: [Modifiers] = [
        .command, .option, .control, [.shift, .command], [.option, .command], [.control, .command],
        [.option, .shift], [.control, .shift], [.control, .option], [.option, .shift, .command],
        [.control, .shift, .command], [.control, .option, .command], [.control, .option, .shift],
        [.control, .option, .shift, .command]
    ]
    private let entries: (String?, Modifiers, ShortcutScene) -> [Shortcut]
    private let onToggle: (String?, Modifiers, Shortcut, ShortcutScene) -> Void
    private let limit = 8

    @FavoriteState private var selectedID: String
    @FavoriteState private var flags = Modifiers.command.rawValue
    @FavoriteState private var selectedScenes: [String: ShortcutScene]
    init(initialBundleID: String?, initialScene: ShortcutScene,
         entries: @escaping (String?, Modifiers, ShortcutScene) -> [Shortcut],
         onToggle: @escaping (String?, Modifiers, Shortcut, ShortcutScene) -> Void) {
        var apps = [
            Profile("", "通用快捷键"), Profile("com.apple.finder", "访达"),
            Profile("com.apple.Safari", "Safari"), Profile("com.openai.codex", "ChatGPT"),
            Profile("org.blenderfoundation.blender", "Blender"), Profile("com.roblox.RobloxStudio", "Roblox Studio"),
            Profile("com.microsoft.VSCode", "VS Code"), Profile("com.apple.TextEdit", "文本编辑"),
            Profile("com.google.Chrome", "Chrome"), Profile("com.microsoft.edgemac", "Edge"),
            Profile("com.brave.Browser", "Brave"), Profile("org.mozilla.firefox", "Firefox"),
            Profile("com.apple.Pages", "Pages"), Profile("com.apple.Terminal", "终端")
        ]
        let initial = initialBundleID ?? ""
        if !apps.contains(where: { $0.id.lowercased() == initial.lowercased() }) {
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: initial).first
            apps.insert(Profile(initial, app?.localizedName ?? initial), at: 1)
        }
        profiles = apps
        let id = apps.first { $0.id.lowercased() == initial.lowercased() }?.id ?? ""
        _selectedID = FavoriteState(initialValue: id)
        _selectedScenes = FavoriteState(initialValue: [id: initialScene])
        self.entries = entries
        self.onToggle = onToggle
    }

    private typealias Manual = CustomBindings.Binding
    private let store = CustomBindings.shared

    private struct Row: Identifiable {
        let profile: Profile
        let chord: Modifiers
        let item: Shortcut
        let custom: Manual?
        let conflict: Bool
        let favorites: Int
        var id: String {
            let key = custom?.id.uuidString ?? item.key
            return "\(profile.id)/\(profile.scene.rawValue)/\(chord.rawValue)/\(key)"
        }
    }

    private struct Draft: Identifiable {
        let id = UUID()
        let profile: Profile
        let chord: Modifiers
        let original: Manual?
    }

    private struct Change {
        let app: Profile
        let before: Manual?
        let after: Manual?
        let wasFavorite: Bool
        var message: String {
            if before == nil { return "已添加自定义提示" }
            return after == nil ? "已删除自定义提示" : "已更新自定义提示"
        }
    }

    private enum Filter { case all, favorites, custom }
    @FavoriteState private var rows: [Row] = []
    @FavoriteState private var query = ""
    @FavoriteState private var allApps = false
    @FavoriteState private var filter = Filter.all
    @FavoriteState private var draft: Draft?
    @FavoriteState private var change: Change?
    @FavoriteState private var undoError: String?

    private var profile: Profile {
        let app = profiles.first { $0.id == selectedID } ?? profiles[0]
        return app.inScene(selectedScenes[app.id] ?? .general)
    }
    private var chord: Modifiers { Modifiers(rawValue: flags) }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var acrossChords: Bool { searching || filter != .all }
    private var groupCount: Int { rows.first?.favorites ?? 0 }
    private var scopeToken: String {
        "\(selectedID)/\(flags)/\(profile.scene.rawValue)/\(allApps)/\(searching)/\(acrossChords)"
    }

    private var filtered: [Row] {
        let search = ShortcutQuery(query)
        var seen = Set<String>()
        return rows.filter { row in
            if filter == .favorites && !row.item.isFavorite { return false }
            if filter == .custom && row.custom == nil { return false }
            guard search.matches(row.item, chord: row.chord, context: row.profile.displayName) else { return false }
            // A shared result points to the selected scene first. Scene-specific commands
            // on the same chord but with a different purpose remain separate results.
            let identity = [row.profile.id, String(row.chord.rawValue), row.item.key, row.item.title]
            return seen.insert(identity.joined(separator: "\u{1f}")).inserted
        }
    }

    var body: some View {
        let visible = filtered
        return VStack(spacing: 0) {
            controls
            Divider()
            List(visible) { row in
                shortcutRow(row)
                    .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
            }
            .listStyle(.inset)
            .id(scopeToken + String(describing: filter))
            .overlay {
                if visible.isEmpty {
                    ContentUnavailableView(
                        searching ? "没有匹配的快捷键" : filter == .favorites ? "还没有收藏" : "暂无快捷键",
                        systemImage: searching ? "magnifyingglass" : filter == .favorites ? "star" : "keyboard",
                        description: Text(searching ? "试试其他关键词，或选择全部应用。" : filter == .favorites ? "在快捷键旁点按星标即可收藏。" : "点按“添加提示”记录自己的快捷键。")
                    )
                }
            }
            Divider()
            HStack {
                if let change {
                    Text(undoError ?? change.message).foregroundStyle(undoError == nil ? Color.secondary : Color.orange)
                    Button("撤销") { undo(change) }.buttonStyle(.link)
                    Button { self.change = nil; undoError = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("关闭提示")
                } else {
                    Text("\(visible.count) 项").foregroundStyle(.secondary)
                }
                Spacer()
                Text(allApps || acrossChords ? "每个应用的每组可收藏 8 项" : "本组已收藏  \(groupCount) / \(limit)")
                    .foregroundStyle(!allApps && !acrossChords && groupCount >= limit ? Color.orange : Color.secondary)
                    .monospacedDigit()
            }
            .font(.callout)
            .padding(.horizontal, 22).frame(height: 38)
        }
        .frame(minWidth: 560, minHeight: 420)
        .onAppear { reload() }
        .onChange(of: scopeToken) { reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if note.object is FavoritesPanel { reload(preserveOrder: true) }
        }
        .sheet(item: $draft) { draft in
            Editor(draft: draft, profiles: profiles, combinations: combinations, entries: entries,
                   save: { app, flags, key, title in
                       let saved = try update(app: app, old: draft.original, flags: flags, key: key, title: title)
                       change = saved
                       finishEditing(app: app, flags: flags)
                   }, delete: { old in
                       change = remove(app: draft.profile, old: old)
                       undoError = nil
                       self.draft = nil
                       reload()
                   }, cancel: { self.draft = nil })
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "star.fill").font(.title2).foregroundStyle(.orange.gradient)
                    .frame(width: 40, height: 40).glassEffect(.regular, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("常用快捷键").font(.title2.bold())
                    Text("点按星标，让常用快捷键优先显示在提示条中。")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    draft = Draft(profile: profile, chord: chord, original: nil)
                } label: { Label("添加提示", systemImage: "plus") }
                    .buttonStyle(.glass).controlSize(.large)
                    .help("添加自定义提示，只影响 DockKeys 的显示。")
            }
            HStack(spacing: 14) {
                Picker("应用", selection: $selectedID) {
                    ForEach(profiles) { app in Text(app.title).tag(app.id) }
                }.disabled(allApps)
                Picker("组合键", selection: $flags) {
                    if acrossChords {
                        Text("全部组合").tag(flags)
                    } else {
                        ForEach(combinations, id: \.rawValue) { combo in
                            Text("\(combo.symbols)  \(combo.keyName)").tag(combo.rawValue)
                        }
                    }
                }.disabled(acrossChords)
                Toggle("全部应用", isOn: $allApps).toggleStyle(.checkbox)
            }
            .pickerStyle(.menu)
            .controlSize(.large)
            if profile.scenes.count > 1 && !allApps {
                HStack {
                    Text("场景").foregroundStyle(.secondary)
                    Picker("场景", selection: Binding(get: { profile.scene }, set: { selectedScenes[selectedID] = $0 })) {
                        ForEach(profile.scenes, id: \.self) { scene in Text(scene.title).tag(scene) }
                    }.pickerStyle(.segmented).labelsHidden()
                }
            }
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("跨组合搜索功能或按键", text: $query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).help("清除搜索")
                    }
                }
                .padding(.horizontal, 10).frame(height: 30)
                .background(.quaternary.opacity(0.7), in: .capsule)
                Picker("筛选", selection: $filter) {
                    Text("全部").tag(Filter.all)
                    Text("已收藏").tag(Filter.favorites)
                    Text("自定义").tag(Filter.custom)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
    }

    private func shortcutRow(_ row: Row) -> some View {
        let item = row.item
        let full = row.favorites >= limit && !item.isFavorite
        let action = item.isFavorite ? "取消收藏" : "收藏"
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).lineLimit(1).help(item.title)
                if allApps || (searching && row.profile.scenes.count > 1) {
                    Text(row.profile.displayName).font(.caption).foregroundStyle(.secondary)
                }
            }
            if row.conflict { Text("冲突，未显示").foregroundStyle(.orange).font(.caption) }
            Spacer()
            if let custom = row.custom {
                Button {
                    draft = Draft(profile: row.profile, chord: row.chord, original: custom)
                } label: { Label("编辑", systemImage: "pencil").font(.callout) }
                    .buttonStyle(.borderless).help("编辑或删除自定义提示")
            }
            HStack(spacing: 5) {
                Text(row.chord.symbols).foregroundStyle(.secondary)
                Text(item.key).frame(minWidth: 17)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.quaternary, in: .rect(cornerRadius: 6))
            }
            .font(.system(size: 13, weight: .medium, design: .rounded))
            Button {
                onToggle(row.profile.bundleID, row.chord, item, row.profile.scene)
                reload(preserveOrder: true)
            } label: {
                Image(systemName: item.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(item.isFavorite ? Color.orange : Color.secondary)
                    .frame(width: 30, height: 30).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(full || row.conflict)
            .accessibilityLabel("\(action)\(row.profile.title)的\(item.title)")
            .help(row.conflict ? "这个按键已被占用，请编辑自定义提示。" : full ? "本组已收藏 8 项，请先取消一项。" : action)
        }
        .frame(minHeight: 34)
    }

    private func reload(preserveOrder: Bool = false) {
        var result: [Row] = []
        let scopes = (allApps ? profiles : [profile]).flatMap { app -> [Profile] in
            let preferred = app.inScene(selectedScenes[app.id] ?? .general)
            if !allApps && !searching { return [preferred] }
            return [preferred] + app.scenes.filter { $0 != preferred.scene }.map(app.inScene)
        }
        for app in scopes {
            for combo in acrossChords ? combinations : [chord] {
                let items = entries(app.bundleID, combo, app.scene)
                var manual = store.bindings(for: combo, bundleID: app.bundleID, scene: app.scene)
                let count = items.filter(\.isFavorite).count
                for item in items {
                    let index = manual.firstIndex { $0.key == item.key && $0.title == item.title }
                    let binding = index.map { manual.remove(at: $0) }
                    result.append(Row(profile: app, chord: combo, item: item,
                                      custom: binding, conflict: false, favorites: count))
                }
                for old in manual {
                    result.append(Row(profile: app, chord: combo, item: Shortcut(key: old.key, title: old.title),
                                      custom: old, conflict: true, favorites: count))
                }
            }
        }
        if preserveOrder {
            // Keep the star under the pointer even when the provider sorts favorites first.
            var rank = [String: Int]()
            for (index, row) in rows.enumerated() { rank[row.id] = index }
            result.sort { (rank[$0.id] ?? Int.max) < (rank[$1.id] ?? Int.max) }
        }
        rows = result
    }

    private func finishEditing(app: Profile, flags: Modifiers) {
        draft = nil
        undoError = nil
        query = ""
        selectedID = app.id
        selectedScenes[app.id] = app.scene
        self.flags = flags.rawValue
        allApps = false
        filter = .all
        reload()
    }

    private func favorite(_ old: Manual?, app: Profile) -> Shortcut? {
        guard let old else { return nil }
        return entries(app.bundleID, old.flags, app.scene).first { $0.isFavorite && $0.key == old.key && $0.title == old.title }
    }

    private func remove(app: Profile, old: Manual) -> Change {
        let pin = favorite(old, app: app)
        if let pin { onToggle(app.bundleID, old.flags, pin, app.scene) }
        store.remove(old)
        return Change(app: app, before: old, after: nil, wasFavorite: pin != nil)
    }

    private enum EditError: LocalizedError {
        case groupFull
        var errorDescription: String? { "目标组合已收藏 8 项，请先取消一项。" }
    }

    private func update(app: Profile, old: Manual?, flags: Modifiers, key: String, title: String,
                        restoreFavorite: Bool? = nil) throws -> Change {
        let available = entries(app.bundleID, flags, app.scene)
        let pin = favorite(old, app: app)
        let keepPin = restoreFavorite ?? (pin != nil)
        if keepPin && (old?.flags != flags || pin == nil) && available.filter(\.isFavorite).count >= limit {
            throw EditError.groupFull
        }
        _ = try store.validate(title: title, key: key, flags: flags, bundleID: app.bundleID, scene: app.scene,
                               replacing: old, available: available)
        if let pin, let old { onToggle(app.bundleID, old.flags, pin, app.scene) }
        let saved: Manual
        do {
            saved = try store.save(title: title, key: key, flags: flags, bundleID: app.bundleID, scene: app.scene,
                                   replacing: old, available: available)
        } catch {
            if let pin, let old { onToggle(app.bundleID, old.flags, pin, app.scene) }
            throw error
        }
        if keepPin, let new = entries(app.bundleID, flags, app.scene).first(where: {
            !$0.isFavorite && $0.key == saved.key && $0.title == saved.title
        }) {
            onToggle(app.bundleID, flags, new, app.scene)
        }
        return Change(app: app, before: old, after: saved, wasFavorite: pin != nil)
    }

    private func undo(_ edit: Change) {
        do {
            if let old = edit.before {
                _ = try update(app: edit.app, old: edit.after, flags: old.flags, key: old.key,
                               title: old.title, restoreFavorite: edit.wasFavorite)
                finishEditing(app: edit.app, flags: old.flags)
            } else if let added = edit.after {
                _ = remove(app: edit.app, old: added)
                reload()
            }
            change = nil
            undoError = nil
        } catch {
            undoError = error.localizedDescription
        }
    }

    private struct Editor: View {
        let draft: Draft
        let profiles: [Profile]
        let combinations: [Modifiers]
        let entries: (String?, Modifiers, ShortcutScene) -> [Shortcut]
        let save: (Profile, Modifiers, String, String) throws -> Void
        let delete: (Manual) -> Void
        let cancel: () -> Void

        @FavoriteState private var selectedID: String
        @FavoriteState private var scene: ShortcutScene
        @FavoriteState private var mask: UInt
        @FavoriteState private var key: String
        @FavoriteState private var title: String
        @FavoriteState private var error: String?

        init(draft: Draft, profiles: [Profile], combinations: [Modifiers],
             entries: @escaping (String?, Modifiers, ShortcutScene) -> [Shortcut],
             save: @escaping (Profile, Modifiers, String, String) throws -> Void,
             delete: @escaping (Manual) -> Void, cancel: @escaping () -> Void) {
            self.draft = draft
            self.profiles = profiles
            self.combinations = combinations
            self.entries = entries
            self.save = save
            self.delete = delete
            self.cancel = cancel
            _selectedID = FavoriteState(initialValue: draft.profile.id)
            _scene = FavoriteState(initialValue: draft.profile.scene)
            _mask = FavoriteState(initialValue: draft.chord.rawValue)
            _key = FavoriteState(initialValue: draft.original?.key ?? "")
            _title = FavoriteState(initialValue: draft.original?.title ?? "")
        }

        private var app: Profile { (profiles.first { $0.id == selectedID } ?? draft.profile).inScene(scene) }
        private var flags: Modifiers { Modifiers(rawValue: mask) }
        private var validation: String? {
            guard !key.isEmpty else { return nil }
            do {
                _ = try CustomBindings.shared.validate(title: title.isEmpty ? "…" : title, key: key, flags: flags,
                    bundleID: app.bundleID, scene: app.scene, replacing: draft.original, available: entries(app.bundleID, flags, app.scene))
                return nil
            } catch { return error.localizedDescription }
        }

        var body: some View {
            let issue = error ?? validation
            return VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.original == nil ? "添加自定义提示" : "编辑自定义提示").font(.title2.bold())
                    Text("只更新 DockKeys 的提示，不会更改应用或系统的实际快捷键。")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                    GridRow {
                        Text("应用")
                        Picker("应用", selection: $selectedID) {
                            ForEach(profiles) { app in Text(app.title).tag(app.id) }
                        }.labelsHidden().disabled(draft.original != nil)
                    }
                    if app.scenes.count > 1 {
                        GridRow {
                            Text("场景")
                            Picker("场景", selection: $scene) {
                                ForEach(app.scenes, id: \.self) { scene in Text(scene.title).tag(scene) }
                            }.labelsHidden().disabled(draft.original != nil)
                        }
                    }
                    GridRow {
                        Text("功能")
                        TextField("例如  插入关键帧", text: $title).textFieldStyle(.roundedBorder)
                    }
                    GridRow {
                        Text("组合键")
                        Picker("组合键", selection: $mask) {
                            ForEach(combinations, id: \.rawValue) { chord in
                                Text("\(chord.symbols)  \(chord.keyName)").tag(chord.rawValue)
                            }
                        }.labelsHidden()
                    }
                    GridRow {
                        Text("按键")
                        TextField("例如  K、Tab、F5、空格、←", text: $key).textFieldStyle(.roundedBorder)
                    }
                }
                .controlSize(.large)
                Group {
                    if let issue {
                        Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    } else if let normalized = CustomBindings.canonicalKey(key) {
                        Text("\(flags.symbols) \(normalized)   \(title)").fontWeight(.medium)
                    } else {
                        Text("冲突检查仅涵盖 DockKeys 已知的快捷键。").foregroundStyle(.secondary)
                    }
                }
                .lineLimit(2).frame(minHeight: 30, alignment: .leading)
                HStack {
                    if let old = draft.original {
                        Button("删除提示", role: .destructive) { delete(old) }
                    }
                    Spacer()
                    Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                    Button("保存") {
                        do { try save(app, flags, key, title) }
                        catch { self.error = error.localizedDescription }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(issue != nil || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || key.isEmpty)
                }
            }
            .padding(24).frame(width: 460)
            .onChange(of: title) { error = nil }
            .onChange(of: key) { error = nil }
            .onChange(of: selectedID) { error = nil; scene = .general }
            .onChange(of: scene) { error = nil }
            .onChange(of: mask) { error = nil }
        }
    }
}
