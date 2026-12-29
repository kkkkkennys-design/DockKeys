import Foundation

/// Use synthetic accessibility metadata and isolated reports only. This never
/// calls detect(_:), asks for permissions or consults a running application.
func runSceneDetectionCases() {
    typealias Focus = SceneDetection.Focus
    func node(_ role: String, id: String = "", subrole: String = "") -> Focus {
        Focus(role: role, subrole: subrole, identifier: id)
    }
    func safari(_ path: Focus...) -> ShortcutScene {
        SceneDetection.classify(path, isStudio: false)
    }
    func studio(_ path: Focus...) -> ShortcutScene {
        SceneDetection.classify(path, isStudio: true)
    }

    let page = node("AXWebArea")
    let secure = node("AXTextField", subrole: "AXSecureTextField")
    let editor = node("AXGroup", id: "Script_Editor")
    let viewport = node("AXGroup", id: "3D-Viewport")
    precondition(safari() == .general && studio() == .general)
    precondition(safari(page) == .web)
    precondition(safari(node("AXLink"), node("AXGroup"), page) == .web)
    for role in ["AXTextField", "AXSearchField", "AXTextArea"] {
        precondition(safari(node(role), page) == .text)
    }
    precondition(safari(secure, page) == .general)
    precondition(safari(node("AXGroup"), secure, page) == .general)
    precondition(safari(node("AXButton"), node("AXToolbar")) == .general)
    precondition(studio(node("AXTextArea"), editor) == .script)
    precondition(studio(node("AXTextArea", id: "LuauEditor")) == .script)
    precondition(studio(node("AXTextArea"), secure, editor) == .general)
    precondition(studio(node("AXTextField"), editor) == .general)
    precondition(studio(node("AXTextArea", id: "ScriptEditorSearch")) == .general)
    precondition(studio(node("AXTextArea")) == .general)
    precondition(studio(viewport) == .studio)
    precondition(studio(node("AXRow"), node("AXOutline", id: "ObjectExplorer")) == .studio)
    precondition(studio(node("AXTextArea"), viewport) == .general)
    precondition(studio(node("AXOutline")) == .general)
    precondition(studio(page) == .general && safari(viewport) == .general)

    do {
        try checkBlenderReports()
    } catch {
        preconditionFailure("Blender 模式报告测试失败，\(error)")
    }
    print("Safari、Roblox Studio 模拟焦点和 Blender 模式、进程隔离、过期回退检查通过")
}

private func checkBlenderReports() throws {
    let files = FileManager.default
    let dir = files.temporaryDirectory.appendingPathComponent("DockKeysTest-" + UUID().uuidString)
    try files.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: dir) }

    let now: TimeInterval = 1_800_000_000
    let a: pid_t = 101, b: pid_t = 202
    func url(_ pid: pid_t) -> URL { dir.appendingPathComponent("blender-\(pid).json") }
    func publish(_ pid: pid_t, _ mode: String, age: TimeInterval = 0) throws {
        let payload: [String: Any] = ["pid": pid, "mode": mode, "heartbeat": now - age]
        try JSONSerialization.data(withJSONObject: payload).write(to: url(pid), options: .atomic)
    }
    // Throw before asserting so the temporary directory is removed on failure.
    struct Mismatch: Error {
        let line: Int
        let actual: ShortcutScene
        let expected: ShortcutScene
    }
    func expect(_ pid: pid_t, _ expected: ShortcutScene, line: Int = #line) throws {
        let result = SceneDetection.blenderScene(pid: pid, directory: dir, now: now)
        guard result == expected else { throw Mismatch(line: line, actual: result, expected: expected) }
    }

    try expect(a, .general)
    try publish(a, "OBJECT")
    try expect(a, .object)
    try expect(b, .general)
    try publish(b, "SCULPT")
    try publish(a, "EDIT_MESH")
    try expect(a, .mesh)
    try expect(b, .sculpt)
    try publish(a, "OBJECT", age: 10)
    try expect(a, .object)
    try publish(a, "OBJECT", age: 10.1)
    try expect(a, .general)
    try expect(b, .sculpt)
    try publish(a, "EDIT_MESH", age: -1)
    try expect(a, .general)
    try publish(a, "POSE")
    try expect(a, .general)

    // Valid bytes belonging to the wrong process must also be rejected.
    try Data(contentsOf: url(b)).write(to: url(a))
    try expect(a, .general)
    for data in [Data(), Data("{".utf8), Data("{}".utf8)] {
        try data.write(to: url(a))
        try expect(a, .general)
    }
    try publish(a, "OBJECT")
    var oversized = try Data(contentsOf: url(a))
    oversized.append(Data(repeating: 32, count: 513)) // Still valid JSON.
    try oversized.write(to: url(a))
    try expect(a, .general)
    try publish(a, "OBJECT")
    let other = dir.appendingPathComponent("other.json")
    try files.moveItem(at: url(a), to: other)
    try files.createSymbolicLink(at: url(a), withDestinationURL: other)
    try expect(a, .general)
    try expect(b, .sculpt)
}
