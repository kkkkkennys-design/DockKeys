import AppKit
import Carbon.HIToolbox

typealias Modifiers = NSEvent.ModifierFlags

extension NSEvent.ModifierFlags {
    static let primaryKeys: Self = [.command, .option, .control]
    static let shortcutKeys: Self = [.command, .option, .control, .shift]

    var ordered: [(glyph: String, name: String, short: String)] {
        let keys: [(Self, String, String, String)] = [
            (.control, "⌃", "Control", "Ctrl"),
            (.option, "⌥", "Option", "Opt"),
            (.shift, "⇧", "Shift", "Shift"),
            (.command, "⌘", "Command", "Cmd")
        ]
        return keys.compactMap { contains($0.0) ? ($0.1, $0.2, $0.3) : nil }
    }

    var symbols: String { ordered.map(\.glyph).joined() }
    var keyName: String {
        let parts = ordered
        return parts.count == 1 ? parts[0].name : parts.map(\.short).joined(separator: " + ")
    }
}

/// Tracks one continuous hold. After a shortcut fires, keep the strip hidden until
/// the primary modifiers are released, even if Shift or another modifier changes.
struct Trigger {
    private(set) var held: Modifiers = []
    private(set) var visible: Modifiers = []
    private(set) var suppressed = false
    private(set) var expanded = false
    private var started: TimeInterval = 0
    private var counter: UInt32 = 0

    enum Action: Equatable { case none, present(Modifiers), expand(Modifiers), hide }

    mutating func update(flags: Modifiers, now: TimeInterval, delay: TimeInterval,
                         inputCount: UInt32, skip: Bool = false, initialAge: TimeInterval = 0) -> Action {
        let shortcut = flags.intersection(.shortcutKeys)
        if shortcut.isDisjoint(with: .primaryKeys) {
            let action: Action = visible.isEmpty ? .none : .hide
            self = Trigger()
            return action
        }
        if held.isEmpty {
            // Account for the first polling interval without accidentally
            // reusing a hold across a wake, space change or menu dismissal.
            started = now - min(0.065, max(0, initialAge))
            counter = inputCount
        }
        held = shortcut
        suppressed = suppressed || skip || counter != inputCount
        if suppressed {
            guard !visible.isEmpty else { return .none }
            visible = []
            return .hide
        }
        let elapsed = now - started
        guard elapsed >= delay else { return .none }
        let expandNow = !expanded && elapsed >= max(0.9, delay + 0.40)
        if expandNow { expanded = true }
        if visible != held {
            visible = held
            return .present(held)
        }
        return expandNow ? .expand(held) : .none
    }
}

enum InputState {
    static var modifiers: Modifiers {
        let state = CGEventSource.flagsState(.combinedSessionState)
        return Modifiers(rawValue: UInt(state.rawValue)).intersection(.shortcutKeys)
    }

    // No event tap, key codes or typed text. A counter change dismisses the strip.
    static var count: UInt32 {
        let state = CGEventSourceStateID.combinedSessionState
        return CGEventSource.counterForEventType(state, eventType: .keyDown)
            &+ CGEventSource.counterForEventType(state, eventType: .leftMouseDown)
            &+ CGEventSource.counterForEventType(state, eventType: .rightMouseDown)
            &+ CGEventSource.counterForEventType(state, eventType: .otherMouseDown)
    }

    static var secure: Bool { IsSecureEventInputEnabled() }
    static var blocked: Bool { secure || NSEvent.pressedMouseButtons != 0 }

    static func firstObservation() -> (age: TimeInterval, skip: Bool) {
        let state = CGEventSourceStateID.combinedSessionState
        let age = CGEventSource.secondsSinceLastEventType(state, eventType: .flagsChanged)
        // A click may have begun and ended before the first poll sampled the buttons.
        let input: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let recent = input.contains {
            CGEventSource.secondsSinceLastEventType(state, eventType: $0) < age
        }
        return (age, recent)
    }
}
