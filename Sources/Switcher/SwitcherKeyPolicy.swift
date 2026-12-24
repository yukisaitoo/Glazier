import Carbon.HIToolbox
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
        /// The trigger with Shift, which goes back where the trigger goes on.
        case backTriggerPressed
        case triggerReleased
        case commandChanged(isDown: Bool)
        case key(code: UInt32, modifiers: Shortcut.Modifiers = [], isRepeat: Bool = false)

        /// The event for the log, without which key it was: a letter typed just after the switcher was meant to close
        /// belongs to the app the user is writing in.
        var logName: String {
            if case .key = self { return "key" }
            return String(describing: self)
        }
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
        /// Asks the selected window's app to quit.
        case quitApp
        /// Ends the selected window's app without asking it.
        case forceQuitApp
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
        case .triggerPressed, .backTriggerPressed:
            effects.append(isOpen ? .move(event == .triggerPressed ? .next : .previous, isRepeat: false) : .open)
            isOpen = true
        case .key(let code, let modifiers, let isRepeat):
            guard isOpen, let effect = Self.effect(ofKey: code, modifiers: modifiers, isRepeat: isRepeat) else { break }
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
    /// where repeating is harmless: moving. Once a press has removed an app the selection sits on another one, so a
    /// held Q would go on to quit that one. Nil for a key the switcher has no use for.
    private static func effect(ofKey code: UInt32, modifiers: Shortcut.Modifiers, isRepeat: Bool) -> Effect? {
        if code == UInt32(kVK_Tab), modifiers.subtracting(.command) == [.shift] { return .move(.previous, isRepeat: isRepeat) }
        // Ending an app loses its unsaved work, so it has a key of its own.
        if code == UInt32(kVK_ANSI_Q), modifiers.subtracting(.command) == [.option] { return isRepeat ? nil : .forceQuitApp }
        // The keys work with Command still held and with nothing held. Any other modifier makes it another key.
        guard modifiers.isSubset(of: [.command]) else { return nil }
        if let direction = moves[Int(code)] { return .move(direction, isRepeat: isRepeat) }
        return isRepeat ? nil : pressedOnce[Int(code)]
    }

    /// What the keys of an open switcher do, in the user's words, for a list of them, with the keys that do it.
    /// Enter on the number pad is left out: it does what Return does. `SwitcherKeyPolicyTests` holds the list to
    /// what the keys do.
    public static let listedKeys: [(title: String, keys: [Shortcut])] = [
        ("Select the next window", [key(kVK_Tab), key(kVK_RightArrow)]),
        ("Select the previous window", [Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.shift]), key(kVK_LeftArrow)]),
        ("Select the window above or below", [key(kVK_UpArrow), key(kVK_DownArrow)]), ("Choose the selected window", [key(kVK_Return)]),
        ("Close the switcher", [key(kVK_Escape)]), ("Close the selected window", [key(kVK_ANSI_W)]),
        ("Minimize or restore the selected window", [key(kVK_ANSI_M)]), ("Enter or exit full screen", [key(kVK_ANSI_F)]),
        ("Quit the selected window’s app", [key(kVK_ANSI_Q)]),
        ("Force quit the selected window’s app", [Shortcut(keyCode: UInt32(kVK_ANSI_Q), modifiers: [.option])])
    ]

    private static func key(_ code: Int) -> Shortcut { Shortcut(keyCode: UInt32(code), modifiers: []) }

    private static let moves: [Int: Direction] = [
        kVK_Tab: .next, kVK_LeftArrow: .previous, kVK_RightArrow: .next, kVK_DownArrow: .rowBelow, kVK_UpArrow: .rowAbove
    ]
    private static let pressedOnce: [Int: Effect] = [
        kVK_Return: .pick(.key), kVK_ANSI_KeypadEnter: .pick(.key), kVK_Escape: .close, kVK_ANSI_W: .closeWindow,
        kVK_ANSI_M: .toggleMinimized, kVK_ANSI_F: .toggleFullScreen, kVK_ANSI_Q: .quitApp
    ]
}
