import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Only store bundle identifiers. A renamed or relocated application keeps its rule.
struct ExclusionRules: Equatable {
    var games: Bool
    var remote: Bool
    private(set) var manual: [String] = []

    init(_ record: [String: Any] = [:]) {
        games = record["games"] as? Bool ?? true
        remote = record["remote"] as? Bool ?? true
        for id in record["manual"] as? [String] ?? [] { add(id) }
    }

    var record: [String: Any] {
        ["games": games, "remote": remote, "manual": manual]
    }

    func contains(_ id: String) -> Bool {
        manual.contains { $0.caseInsensitiveCompare(id) == .orderedSame }
    }

    mutating func add(_ identifier: String) {
        let id = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !contains(id) else { return }
        manual.append(id)
    }

    mutating func remove(_ id: String) {
        manual.removeAll { $0.caseInsensitiveCompare(id) == .orderedSame }
    }

    // Exact matches deliberately exclude helpers, launchers and developer tools.
    private static let remoteApps: Set<String> = [
        "tv.parsec.www", "com.netease.uuremote", "com.apple.screensharing",
        "com.microsoft.rdc.macos", "com.teamviewer.teamviewer", "com.anydesk.anydesk"
    ]

    func hides(_ bundleID: String?, category: @autoclosure () -> String?) -> Bool {
        let id = bundleID?.lowercased() ?? ""
        if contains(id) { return true }
        if id == "com.roblox.robloxstudio" || id == "org.blenderfoundation.blender" { return false }
        if Self.remoteApps.contains(id) { return remote }
        guard games else { return false }
        if id == "com.roblox.robloxplayer" { return true }
        guard let value = category()?.lowercased(), value.hasPrefix("public.app-category.") else { return false }
        return value == "public.app-category.games" || value.hasSuffix("-games")
    }
}

final class Exclusions {
    private let defaults: UserDefaults
    private static let storageKey = "exclusions.v1"
    private var rules: ExclusionRules
    private var categories: [URL: String] = [:]
    private var controller: NSWindowController?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        rules = ExclusionRules(defaults.dictionary(forKey: Self.storageKey) ?? [:])
    }

    func shouldHide(_ app: NSRunningApplication?) -> Bool {
        guard let app, app != .current else { return false }
        return rules.hides(app.bundleIdentifier, category: category(at: app.bundleURL))
    }

    private func category(at url: URL?) -> String? {
        guard let url else { return nil }
        if let cached = categories[url] { return cached }
        // Most apps have no category. Remember those misses as well.
        let result = Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String ?? ""
        categories[url] = result
        return result
    }

    func show(current: NSRunningApplication?, onChange: @escaping () -> Void) {
        let window: NSWindow
        if let existing = controller?.window {
            window = existing
        } else {
            window = ExclusionsPanel(contentRect: NSRect(x: 0, y: 0, width: 544, height: 492),
                                     styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                     backing: .buffered, defer: false)
            window.title = "忽略的应用"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 500, height: 422)
            window.center()
            controller = NSWindowController(window: window)
        }
        let view = ExclusionsEditor(rules: rules, current: current == .current ? nil : current,
                                    choose: { [weak window] receive in
            guard let window else { return }
            let panel = NSOpenPanel()
            panel.title = "选择要忽略的应用"
            panel.prompt = "添加"
            panel.allowedContentTypes = [.applicationBundle]
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = false
            panel.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
            panel.beginSheetModal(for: window) { result in
                if result == .OK { receive(panel.urls) }
            }
        }, onChange: { [weak self] updated in
            guard let self, updated != self.rules else { return }
            self.rules = updated
            self.defaults.set(updated.record, forKey: Self.storageKey)
            onChange()
        })
        let frame = window.frame
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []
        window.contentViewController = host
        window.setFrame(frame, display: false)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

private final class ExclusionsPanel: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct ExcludedApp: Identifiable {
    let id: String
    let name: String
    let icon: NSImage?

    init(_ id: String, url: URL? = nil) {
        self.id = id
        if let path = (url ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id))?.path {
            let displayName = FileManager.default.displayName(atPath: path)
            name = displayName.hasSuffix(".app") ? String(displayName.dropLast(4)) : displayName
            icon = NSWorkspace.shared.icon(forFile: path)
        } else {
            name = id
            icon = nil
        }
    }
}

private typealias ExclusionState<Value> = SwiftUI.State<Value>

private struct ExclusionsEditor: View {
    @ExclusionState private var rules: ExclusionRules
    @ExclusionState private var apps: [ExcludedApp]
    @ExclusionState private var notice: String?
    let current: NSRunningApplication?
    let choose: (@escaping ([URL]) -> Void) -> Void
    let onChange: (ExclusionRules) -> Void

    init(rules: ExclusionRules, current: NSRunningApplication?,
         choose: @escaping (@escaping ([URL]) -> Void) -> Void, onChange: @escaping (ExclusionRules) -> Void) {
        _rules = ExclusionState(initialValue: rules)
        _apps = ExclusionState(initialValue: rules.manual.map { ExcludedApp($0) })
        self.current = current
        self.choose = choose
        self.onChange = onChange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "eye.slash")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(.blue.gradient)
                        .frame(width: 40, height: 40)
                        .glassEffect(.regular, in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("自动忽略").font(.title2.bold())
                        Text("这些应用在前台时，按住修饰键不会弹出提示条。")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 11) {
                    option("游戏", "系统标为游戏的应用和 Roblox 玩家端", "gamecontroller", isOn: $rules.games)
                    Divider()
                    option("远程桌面", "Parsec、UU 远程、屏幕共享等", "desktopcomputer", isOn: $rules.remote)
                }
                .padding(14)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 16))

                HStack(spacing: 9) {
                    Text("手动忽略").font(.headline)
                    Text("\(apps.count)").foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    let name = current?.localizedName ?? "当前应用"
                    Button {
                        guard let id = current?.bundleIdentifier else { return }
                        add(id, from: current?.bundleURL)
                    } label: {
                        Text("添加「\(name)」").lineLimit(1).truncationMode(.middle).frame(maxWidth: 166)
                    }
                    .disabled(current?.bundleIdentifier.map { rules.contains($0) } ?? true)
                    .help("添加打开设置前使用的应用")
                    Button("选择应用…") { choose(addSelected) }
                }
                .controlSize(.large)
                if let notice {
                    Text(notice).font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 17)
            Divider()
            List(apps) { app in
                HStack(spacing: 11) {
                    if let icon = app.icon {
                        Image(nsImage: icon).resizable().frame(width: 32, height: 32)
                    } else {
                        Image(systemName: "app.dashed").frame(width: 32, height: 32)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).lineLimit(1)
                        if app.name != app.id {
                            Text(app.id).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    Button("移除") {
                        notice = nil
                        rules.remove(app.id)
                        apps.removeAll { $0.id == app.id }
                    }
                    .accessibilityLabel("移除\(app.name)")
                }
                .padding(.vertical, 4)
            }
            .listStyle(.inset)
            .overlay {
                if apps.isEmpty {
                    Text("还没有手动忽略的应用").foregroundStyle(.secondary)
                }
            }
        }
        .frame(minWidth: 500, minHeight: 422)
        .onChange(of: rules) { onChange(rules) }
    }

    private func option(_ name: String, _ label: String, _ symbol: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.secondary).font(.title3).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).fontWeight(.medium)
                Text(label).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(name, isOn: isOn).labelsHidden().toggleStyle(.switch)
        }
    }

    private func add(_ id: String, from url: URL?) {
        guard !rules.contains(id) else { return }
        rules.add(id)
        apps.append(ExcludedApp(id, url: url))
        notice = nil
    }

    private func addSelected(_ urls: [URL]) {
        let before = apps.count
        var invalid = false
        for url in urls {
            guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty,
                  id.caseInsensitiveCompare(Bundle.main.bundleIdentifier ?? "") != .orderedSame else {
                invalid = true
                continue
            }
            add(id, from: url)
        }
        if invalid { notice = "已跳过 DockKeys 自身或缺少应用标识的项目。" }
        else if before == apps.count { notice = "所选应用已在列表中。" }
    }
}
