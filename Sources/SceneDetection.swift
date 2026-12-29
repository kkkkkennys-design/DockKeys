import AppKit
import ApplicationServices

enum SceneDetection {
    static func detect(_ app: NSRunningApplication) -> ShortcutScene {
        guard let id = app.bundleIdentifier?.lowercased(),
              !app.isTerminated, app.processIdentifier > 0 else { return .general }
        switch id {
        case "org.blenderfoundation.blender":
            guard let caches = FileManager.default.urls(for: .cachesDirectory,
                                                       in: .userDomainMask).first else { return .general }
            return blenderScene(pid: app.processIdentifier, directory: caches.appendingPathComponent("DockKeys"))
        case "com.apple.safari", "com.apple.safaritechnologypreview", "com.roblox.robloxstudio":
            // Never request trust. Do not fetch titles, values, selected text or URLs.
            guard AXIsProcessTrusted() else { return .general }
            let studio = id == "com.roblox.robloxstudio"
            let path = focusedPath(pid: app.processIdentifier, identifiers: studio)
            return classify(path, isStudio: studio)
        default: return .general
        }
    }

    private struct Report: Decodable {
        let pid: pid_t
        let mode: String
        let heartbeat: TimeInterval
    }

    static func blenderScene(pid: pid_t, directory: URL,
                             now: TimeInterval = Date().timeIntervalSince1970) -> ShortcutScene {
        let url = directory.appendingPathComponent("blender-\(pid).json")
        // Stay bounded even if the cache was replaced with something unexpected.
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return .general }
        defer { close(fd) }
        var metadata = stat()
        guard fstat(fd, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG,
              metadata.st_uid == getuid(), (1...512).contains(metadata.st_size) else { return .general }
        var data = Data(count: Int(metadata.st_size))
        let length = data.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
        guard length == data.count,
              let report = try? JSONDecoder().decode(Report.self, from: data),
              report.pid == pid, (0...10).contains(now - report.heartbeat) else { return .general }
        switch report.mode {
        case "OBJECT": return .object
        case "EDIT_MESH": return .mesh
        case "SCULPT": return .sculpt
        default: return .general
        }
    }

    struct Focus {
        let role: String
        let subrole: String
        let identifier: String
    }

    // The focused element comes first, followed by a few of its ancestors.
    static func classify(_ path: [Focus], isStudio: Bool) -> ShortcutScene {
        guard let focus = path.first, !path.contains(where: { $0.subrole == "AXSecureTextField" })
        else { return .general }
        if !isStudio {
            for node in path {
                switch node.role {
                case "AXTextField", "AXTextArea", "AXSearchField": return .text
                case "AXWebArea": return .web
                default: continue
                }
            }
            return .general
        }

        // Studio's accessibility tree varies by release. A bare text area could
        // also be output, the command bar or a plugin. Require a specific ID.
        let ids = Set(path.map { node in
            node.identifier.lowercased().filter { $0.isLetter || $0.isNumber }
        })
        if focus.role == "AXTextArea",
           !ids.isDisjoint(with: ["scripteditor", "robloxscripteditor", "luaueditor",
                                  "scripteditorwidget", "scripteditortextarea"]) {
            return .script
        }
        if ["AXGroup", "AXLayoutArea", "AXScrollArea", "AXUnknown"].contains(focus.role),
           !ids.isDisjoint(with: ["viewport3d", "3dviewport", "studioviewport", "robloxviewport"]) {
            return .studio
        }
        if ["AXOutline", "AXRow", "AXCell"].contains(focus.role),
           !ids.isDisjoint(with: ["explorer", "objectexplorer", "explorertree", "objectexplorerdock"]) {
            return .studio
        }
        return .general
    }

    private static func focusedPath(pid: pid_t, identifiers: Bool) -> [Focus] {
        // AX timeouts apply only to the individual element reference. Bound
        // every round trip and the entire traversal, including unresponsive apps.
        let deadline = ProcessInfo.processInfo.systemUptime + 0.025
        func prepare(_ element: AXUIElement) -> Bool {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            return remaining >= 0.001 &&
                AXUIElementSetMessagingTimeout(element, Float(min(0.012, remaining))) == .success
        }
        func element(_ raw: CFTypeRef?) -> AXUIElement? {
            guard let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
            return (raw as! AXUIElement)
        }
        let app = AXUIElementCreateApplication(pid)
        var raw: CFTypeRef?
        guard prepare(app),
              AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &raw) == .success,
              var node = element(raw) else { return [] }
        var attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXParentAttribute]
        if identifiers { attributes.append(kAXIdentifierAttribute) }
        var result: [Focus] = []
        for _ in 0..<5 {
            var rawValues: CFArray?
            guard prepare(node),
                  AXUIElementCopyMultipleAttributeValues(node, attributes as CFArray, [], &rawValues) == .success,
                  let values = rawValues as? [AnyObject], values.count == attributes.count,
                  let role = values[0] as? String else { break }
            let subrole = values[1] as? String ?? ""
            let identifier = identifiers ? (values[3] as? String ?? "") : ""
            result.append(Focus(role: role, subrole: subrole, identifier: identifier))
            if subrole == "AXSecureTextField" || role == "AXWindow" || role == "AXApplication" { break }
            if !identifiers && ["AXWebArea", "AXTextField", "AXTextArea", "AXSearchField"].contains(role) { break }
            guard let parent = element(values[2]) else { break }
            node = parent
        }
        return result
    }
}
