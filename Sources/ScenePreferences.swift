import AppKit

/// A manual choice is per application. An absent choice means automatic,
/// and the explicit "general" option disables detection for that application.
final class ScenePreferences {
    static let groups = [
        ("Blender", "org.blenderfoundation.blender"),
        ("Roblox Studio", "com.Roblox.RobloxStudio"),
        ("Safari", "com.apple.Safari")
    ]
    private let preferences: UserDefaults

    init(defaults: UserDefaults = .standard) { preferences = defaults }

    private func key(for id: String) -> String {
        let app = id.lowercased()
        return "scene." + (app == "com.apple.safaritechnologypreview" ? "com.apple.safari" : app)
    }

    func manual(_ id: String) -> ShortcutScene? {
        guard let raw = preferences.string(forKey: key(for: id)),
              let choice = ShortcutScene(rawValue: raw),
              choice == .general || ShortcutScene.choices(for: id).contains(choice) else { return nil }
        return choice
    }

    func set(_ scene: ShortcutScene?, for id: String) {
        if let scene { preferences.set(scene.rawValue, forKey: key(for: id)) }
        else { preferences.removeObject(forKey: key(for: id)) }
    }

    func current(_ app: NSRunningApplication?) -> ShortcutScene {
        guard let app, let id = app.bundleIdentifier, !ShortcutScene.choices(for: id).isEmpty else { return .general }
        if let choice = manual(id) { return choice }
        return SceneDetection.detect(app)
    }
}
