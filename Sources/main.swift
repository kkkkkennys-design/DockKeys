import AppKit
import ServiceManagement

final class DockKeysApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let preferences = UserDefaults.standard
    private let panel = StripPanel()
    private let library = ShortcutLibrary()
    private let favorites = FavoritesWindow()
    private let appearance = AppearanceWindow()
    private let exclusions = Exclusions()
    private let scenes = ScenePreferences()
    private var sceneItems: [NSMenuItem] = []
    private var savingEnergy = true
    private var energyItem: NSMenuItem!
    private var excluded = false
    private var appearancePreview = false
    private var lastExternalApp: NSRunningApplication?
    private var shownScreen: NSScreen?
    private var hasMore = false
    private var previewFlags: Modifiers = []
    private var expands = true
    private var expandItem: NSMenuItem!
    private let menu = NSMenu(title: "DockKeys")
    private var status: NSStatusItem!
    private var timer: Timer?
    private var monitorActivity: NSObjectProtocol?
    private var pollingQuickly = false
    private var trigger = Trigger()
    private var sessionSleeping = false
    private var userInactive = false
    private var menuTracking = false
    private var previewEnd: TimeInterval?
    private var previewInput: UInt32 = 0
    private var paused = false
    private var contextual = true
    private var delayMS = 250
    private var enabledItem: NSMenuItem!
    private var appItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var delayItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        preferences.register(defaults: ["delayMS": 250, "contextual": true, "expandOnHold": true, "saveEnergy": true])
        delayMS = preferences.integer(forKey: "delayMS")
        contextual = preferences.bool(forKey: "contextual")
        expands = preferences.bool(forKey: "expandOnHold")
        savingEnergy = preferences.bool(forKey: "saveEnergy")
        rememberForeground()
        excluded = exclusions.shouldHide(lastExternalApp)
        installMenu()
        observeWorkspace()
        schedule()
        if !excluded && !preferences.bool(forKey: "hasLaunched") {
            preferences.set(true, forKey: "hasLaunched")
            preview(.command)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Reopening the app provides a second way into settings on Macs
        // that collapse extra status icons behind the camera housing.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.menuTracking, let screen = NSScreen.main else { return }
            let area = screen.visibleFrame
            let point = NSPoint(x: round(area.midX - self.menu.size.width/2),
                                y: round(area.midY + self.menu.size.height/2))
            self.menu.popUp(positioning: nil, at: point, in: nil)
        }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        endMonitoring()
        panel.hide(immediate: true)
    }

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(appChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged(_:)), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(workspaceChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private func rememberForeground() {
        guard let current = NSWorkspace.shared.frontmostApplication, current != NSRunningApplication.current,
              current.activationPolicy == .regular else { return }
        lastExternalApp = current
    }

    @objc private func appChanged() {
        rememberForeground()
        let hidden = exclusions.shouldHide(lastExternalApp)
        if excluded != hidden || (previewEnd != nil && !NSApp.isActive) {
            excluded = hidden
            reset()
            schedule()
            return
        }
        if !trigger.visible.isEmpty, previewEnd == nil, !menuTracking, !InputState.blocked {
            present(trigger.visible, expanded: trigger.expanded)
        }
    }

    @objc private func workspaceChanged(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification: sessionSleeping = true
        case NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification: sessionSleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: userInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: userInactive = false
        default: break
        }
        reset()
        schedule()
    }

    private func reset() {
        previewEnd = nil
        shownScreen = nil
        hasMore = false
        panel.hide(immediate: true)
        trigger = Trigger()
    }

    private func endMonitoring() {
        if let token = monitorActivity {
            ProcessInfo.processInfo.endActivity(token)
            monitorActivity = nil
        }
    }

    private func schedule(fast: Bool = false) {
        timer?.invalidate()
        timer = nil
        pollingQuickly = fast
        guard !sessionSleeping, !userInactive, !menuTracking, ((!paused && !excluded) || previewEnd != nil) else {
            endMonitoring()
            return
        }
        if !fast && savingEnergy {
            endMonitoring()
        } else if monitorActivity == nil {
            // Keep latency predictable during a hold without blocking system sleep.
            monitorActivity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "响应长按修饰键")
        }
        let interval: TimeInterval = fast ? 0.018 : (savingEnergy ? 0.075 : 0.05)
        let t = Timer(timeInterval: interval, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = fast ? 0.003 : 0.010
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func poll() {
        let flags = InputState.modifiers
        let active = !flags.isDisjoint(with: .primaryKeys)
        let now = ProcessInfo.processInfo.systemUptime
        if let end = previewEnd {
            if !InputState.secure && !active && now < end && ((appearancePreview && NSApp.isActive) || (InputState.count == previewInput && !InputState.blocked)) {
                if hasMore && now >= end - 5.1 { present(previewFlags, expanded: true) }
                return
            }
            previewEnd = nil
            panel.hide(immediate: active)
            if paused || excluded { schedule(); return }
        }
        if !active && trigger.held.isEmpty { return }
        // Once a shortcut fires only the release matters. Skip the input counters.
        if active && trigger.suppressed { return }
        let count = active ? InputState.count : 0
        let initial = active && trigger.held.isEmpty ? InputState.firstObservation() : (age: 0.0, skip: false)
        let skip = active && (InputState.blocked || initial.skip)
        let action = trigger.update(flags: flags, now: now, delay: Double(delayMS) / 1000,
                                    inputCount: count, skip: skip, initialAge: initial.age)
        let fast = active
        if fast != pollingQuickly { schedule(fast: fast) }

        switch action {
        case .present(let combination): present(combination, expanded: trigger.expanded)
        case .expand(let combination):
            if hasMore { present(combination, expanded: true) }
        case .hide:
            shownScreen = nil
            hasMore = false
            panel.hide(immediate: InputState.secure)
        case .none:
            if let screen = shownScreen, !trigger.visible.isEmpty, !screen.frame.contains(NSEvent.mouseLocation) {
                present(trigger.visible, expanded: trigger.expanded)
            }
        }
    }

    private func present(_ flags: Modifiers, expanded: Bool) {
        rememberForeground()
        library.refresh()
        let app = contextual ? lastExternalApp : nil
        let id = app?.bundleIdentifier
        if previewEnd == nil && exclusions.shouldHide(lastExternalApp) {
            excluded = true
            reset()
            schedule()
            return
        }
        let scene = scenes.current(app)
        let items = library.entries(id, flags, scene: scene)
        hasMore = expands && !expanded && items.count > 8
        guard !items.isEmpty else {
            shownScreen = nil
            panel.hide()
            return
        }
        let entries = Array(items.prefix(hasMore ? 8 : 14))
        let known = library.profile(id) != nil
        let icon = known ? app?.icon : NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
        shownScreen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let name = scene != .general ? scene.title : (known ? (app?.localizedName ?? "当前应用") : "通用快捷键")
        panel.show(StripContext(flags: flags, appName: name, icon: icon, entries: entries, hasMore: hasMore))
    }

    private func preview(_ flags: Modifiers, styling: Bool = false) {
        guard !sessionSleeping, !userInactive, !InputState.secure, (styling || !InputState.blocked) else { return }
        appearancePreview = styling
        trigger = Trigger()
        previewEnd = ProcessInfo.processInfo.systemUptime + 6
        previewInput = InputState.count
        previewFlags = flags
        present(flags, expanded: false)
        schedule()
    }

    @objc private func editFavorites() {
        rememberForeground()
        let bundle = contextual ? library.profile(lastExternalApp?.bundleIdentifier) : nil
        library.refresh(force: true)
        let model = library
        let mode = contextual ? scenes.current(lastExternalApp) : .general
        let initial = ShortcutScene.choices(for: bundle).contains(mode) ? mode : .general
        DispatchQueue.main.async { [weak self] in
            self?.favorites.show(initialBundleID: bundle, initialScene: initial, entries: { id, flags, scene in
                model.refresh()
                return model.entries(id, flags, scene: scene)
            }, onToggle: { id, flags, item, scene in model.toggle(id, flags, item, scene: scene) })
        }
    }

    @objc private func toggleExpand() {
        expands.toggle()
        preferences.set(expands, forKey: "expandOnHold")
        refreshMenu()
    }

    @objc private func showAppearance() {
        DispatchQueue.main.async { [weak self] in
            self?.appearance.show { [weak self] in self?.preview(.command, styling: true) }
        }
    }

    @objc private func manageExclusions() {
        rememberForeground()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.exclusions.show(current: self.lastExternalApp) { [weak self] in
                guard let self else { return }
                self.excluded = self.exclusions.shouldHide(self.lastExternalApp)
                self.reset()
                self.schedule()
            }
        }
    }

    @objc private func chooseScene(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        scenes.set(item.tag < 0 ? nil : ShortcutScene.allCases[item.tag], for: id)
        refreshMenu()
    }

    private func sceneMenu() -> NSMenu {
        let result = NSMenu()
        for (name, id) in ScenePreferences.groups {
            let options = NSMenu()
            let auto = add("自动识别", action: #selector(chooseScene(_:)), in: options)
            auto.tag = -1
            auto.representedObject = id
            sceneItems.append(auto)
            options.addItem(.separator())
            for mode in [.general] + ShortcutScene.choices(for: id) {
                let item = add(mode.title, action: #selector(chooseScene(_:)), in: options)
                item.tag = ShortcutScene.allCases.firstIndex(of: mode)!
                item.representedObject = id
                sceneItems.append(item)
            }
            add(name, action: nil, in: result).submenu = options
        }
        result.addItem(.separator())
        add("自动识别说明…", action: #selector(sceneHelp), in: result)
        return result
    }

    @objc private func sceneHelp() {
        let alert = NSAlert()
        alert.messageText = "根据编辑场景显示快捷键"
        alert.informativeText = "Safari 和 Roblox Studio 可在获得辅助功能权限后识别当前控件类型。Blender 可通过配套插件报告工作模式。\n\n无法判断时会显示综合列表，也可以在「应用场景」中手动指定。手动切换和基础提示无需额外权限。"
        alert.addButton(withTitle: "知道了")
        alert.addButton(withTitle: "打开辅助功能设置")
        if alert.runModal() == .alertSecondButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func toggleEnergy() {
        savingEnergy.toggle()
        preferences.set(savingEnergy, forKey: "saveEnergy")
        refreshMenu()
        schedule()
    }

    private func installMenu() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.autosaveName = "DockKeys"
        status.button?.toolTip = "DockKeys · 按住 ⌘、⌥ 或 ⌃ 查看快捷键"
        status.button?.setAccessibilityLabel("DockKeys 快捷键提示")
        menu.delegate = self
        menu.addItem(NSMenuItem.sectionHeader(title: "DockKeys"))
        let guide = NSMenuItem(title: "按住 ⌘、⌥ 或 ⌃ 查看快捷键", action: nil, keyEquivalent: "")
        guide.isEnabled = false
        menu.addItem(guide)
        menu.addItem(.separator())
        let favoritesItem = add("快捷键与收藏…", action: #selector(editFavorites))
        favoritesItem.image = NSImage(systemSymbolName: "star", accessibilityDescription: nil)
        let style = add("提示条外观…", action: #selector(showAppearance))
        style.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)
        let exclude = add("忽略的应用…", action: #selector(manageExclusions))
        exclude.image = NSImage(systemSymbolName: "minus.circle", accessibilityDescription: nil)
        add("应用场景", action: nil).submenu = sceneMenu()
        menu.addItem(.separator())
        enabledItem = add("显示快捷键提示", action: #selector(toggleEnabled))
        appItem = add("根据当前应用切换", action: #selector(toggleApp))
        expandItem = add("长按自动展开", action: #selector(toggleExpand))
        expandItem.toolTip = "先显示 8 项，继续按住展开到最多 14 项。关闭后直接显示完整提示条。"
        let delays = NSMenu()
        for ms in [0, 150, 250, 400, 600, 1000] {
            let title = ms == 0 ? "立即显示" : String(format: "%.2f 秒", Double(ms) / 1000)
            let item = add(title, action: #selector(changeDelay(_:)), in: delays)
            item.tag = ms
            delayItems.append(item)
        }
        add("按住多久显示", action: nil).submenu = delays
        let demos = NSMenu()
        let combinations: [Modifiers] = [.command, .option, .control, [.shift, .command], [.option, .command], [.control, .command]]
        for flags in combinations {
            let item = add("\(flags.symbols)　\(flags.keyName)", action: #selector(choosePreview(_:)), in: demos)
            item.tag = Int(flags.rawValue)
        }
        add("预览提示条", action: nil).submenu = demos
        menu.addItem(.separator())
        energyItem = add("节能模式", action: #selector(toggleEnergy))
        energyItem.toolTip = "空闲时降低检测频率，允许系统调度后台活动。"
        loginItem = add("登录时打开", action: #selector(toggleLogin))
        add("退出 DockKeys", action: #selector(quit))
        status.menu = menu
        refreshMenu()
    }

    @discardableResult
    private func add(_ title: String, action: Selector?, in parent: NSMenu? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        (parent ?? menu).addItem(item)
        return item
    }

    private func refreshMenu() {
        let symbol = paused ? "pause.circle" : "command.square"
        let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: "DockKeys")
        icon?.isTemplate = true
        status.button?.image = icon
        enabledItem.state = paused ? .off : .on
        appItem.state = contextual ? .on : .off
        expandItem.state = expands ? .on : .off
        energyItem.state = savingEnergy ? .on : .off
        for item in sceneItems {
            guard let id = item.representedObject as? String else { continue }
            let selected = scenes.manual(id).flatMap { ShortcutScene.allCases.firstIndex(of: $0) } ?? -1
            item.state = item.tag == selected ? .on : .off
        }
        for item in delayItems { item.state = item.tag == delayMS ? .on : .off }
        switch SMAppService.mainApp.status {
        case .enabled: loginItem.state = .on
        case .requiresApproval: loginItem.state = .mixed
        default: loginItem.state = .off
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        rememberForeground()
        menuTracking = true
        reset()
        schedule()
        refreshMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        menuTracking = false
        schedule()
    }

    @objc private func toggleEnabled() {
        paused.toggle()
        reset()
        refreshMenu()
        schedule()
    }

    @objc private func toggleApp() {
        contextual.toggle()
        preferences.set(contextual, forKey: "contextual")
        refreshMenu()
    }

    @objc private func changeDelay(_ item: NSMenuItem) {
        delayMS = item.tag
        preferences.set(delayMS, forKey: "delayMS")
        refreshMenu()
    }

    @objc private func choosePreview(_ item: NSMenuItem) {
        let flags = Modifiers(rawValue: UInt(item.tag))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.preview(flags) }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法更改登录项"
            alert.informativeText = "请在「系统设置 → 通用 → 登录项与扩展」中添加或移除 DockKeys。\n\(error.localizedDescription)"
            alert.runModal()
        }
        refreshMenu()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

let application = NSApplication.shared
let delegate = DockKeysApp()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
