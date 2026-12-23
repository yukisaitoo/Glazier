import Settings

/// What the switcher does with each key it hears: open, move, pick, close, or act on the selected window.
///
/// Three sources feed it. The hotkey reports Command Tab going down and Tab coming up. A tap reports Command
/// going down and coming up. A key monitor reports every other key, and only while the panel has the keyboard.
/// macOS can deliver the three late, in another order than the keys were pressed, or drop a Command release
/// altogether. So before and after each event the policy looks at whether Command is down right now, and picks
/// for a release that never came: before, so that the pick is the window the user was looking at and not the one
/// this event moves to, and after, for a panel this event opened with Command already up.
public struct SwitcherKeyPolicy: Equatable, Sendable {
    public enum Direction: Equatable, Sendable {
        case next
        case previous
        case rowAbove
        case rowBelow
    }

    public enum PickReason: Equatable, Sendable {
        case key
        case commandReleased
        /// Command read as up though its release was never reported.
        case lostRelease
    }

    public enum Event: Equatable, Sendable {
        case triggerPressed
        case triggerReleased
        case commandChanged(isDown: Bool)
        case key(code: UInt32, modifiers: Shortcut.Modifiers = [], isRepeat: Bool = false)
    }

    public enum Effect: Equatable, Sendable {
        case open
        /// A move made by a key that is being held down must stop at the end of the list and not wrap around.
        case move(Direction, isRepeat: Bool)
        case pick(PickReason)
        case close
        case closeWindow
        case toggleMinimized
        case toggleFullScreen
        /// A held Q must not go on to kill the app: `QuitPolicy` needs to know.
        case quitApp(isRepeat: Bool)
    }

    /// Whether the panel is up, as far as the keys are concerned.
    public private(set) var isOpen = false
    /// False: letting go of Command picks the selected window. True: the panel stays until a key or a click.
    public var staysOpenOnRelease: Bool

    public init(staysOpenOnRelease: Bool) {
        self.staysOpenOnRelease = staysOpenOnRelease
    }

    /// The panel went away for a reason that was not a key: a click, Mission Control, an app the shortcut is off for.
    public mutating func closed() {
        isOpen = false
    }

    /// `commandIsDown` is whether Command is held at this moment, asked of macOS and not taken from an event.
    public mutating func handle(_ event: Event, commandIsDown: Bool) -> [Effect] {
        if case .commandChanged(let isDown) = event {
            guard !isDown, isOpen, !staysOpenOnRelease else { return [] }
            isOpen = false
            return [.pick(.commandReleased)]
        }
        var effects = settled(commandIsDown)
        switch event {
        case .triggerPressed:
            effects.append(isOpen ? .move(.next, isRepeat: false) : .open)
            isOpen = true
        case .key(let code, let modifiers, let isRepeat):
            // The keys work with Command still held and with nothing held. Any other modifier makes it another key.
            guard isOpen, modifiers.isSubset(of: [.command]), let effect = Self.effect(ofKey: code, isRepeat: isRepeat) else { break }
            effects.append(effect)
            if effect == .close || effect == .pick(.key) { isOpen = false }
        case .triggerReleased, .commandChanged:
            break
        }
        return effects + settled(commandIsDown)
    }

    private mutating func settled(_ commandIsDown: Bool) -> [Effect] {
        guard isOpen, !staysOpenOnRelease, !commandIsDown else { return [] }
        isOpen = false
        return [.pick(.lostRelease)]
    }

    /// Keys are told by their place on the keyboard, whatever the layout prints on them. A held key repeats only
    /// where repeating is harmless: moving. Nil for a key the switcher has no use for.
    private static func effect(ofKey code: UInt32, isRepeat: Bool) -> Effect? {
        if let direction = moves[code] { return .move(direction, isRepeat: isRepeat) }
        // Key code 12 is Q.
        if code == 12 { return .quitApp(isRepeat: isRepeat) }
        return isRepeat ? nil : pressedOnce[code]
    }

    /// What the keys of an open switcher do, in the user's words, for a list of them, with the key codes that do
    /// it. Enter on the number pad is left out: it does what Return does. `SwitcherKeyPolicyTests` holds the list
    /// to what the keys do.
    public static let listedKeys: [(title: String, keyCodes: [UInt32])] = [
        ("Select the next window", [48, 124]), ("Select the previous window", [123]),
        ("Select the window above or below", [126, 125]), ("Choose the selected window", [36]), ("Close the switcher", [53]),
        ("Close the selected window", [13]), ("Minimize or restore the selected window", [46]),
        ("Enter or exit full screen", [3]), ("Quit the selected window's app", [12])
    ]

    /// Tab and the four arrow keys.
    private static let moves: [UInt32: Direction] = [48: .next, 123: .previous, 124: .next, 125: .rowBelow, 126: .rowAbove]
    /// Return, Enter on the number pad, Escape, W, M and F.
    private static let pressedOnce: [UInt32: Effect] = [
        36: .pick(.key), 76: .pick(.key), 53: .close, 13: .closeWindow, 46: .toggleMinimized, 3: .toggleFullScreen
    ]
}
