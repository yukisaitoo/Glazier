/// When the Space number box shows a number, loses it and goes away.
///
/// With no transition the box is on every Space, so it can stay up through switches made one after another and
/// only its number changes. With the quick slide it is on one Space, so each number slides away with its Space.
public struct SpaceNumberPolicy: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// A switch is about to be posted. It may still fail to post, and then no `didSwitch` follows.
        case willSwitch
        /// A switch this app made has landed on the Space at `index`, counted from the left, starting at 0.
        case didSwitch(index: Int, isMissionControlOpen: Bool)
        /// `showTime` has passed since the last `show` or `blank`.
        case timerFired
        case settingsChanged
    }

    public enum Effect: Equatable, Sendable {
        /// Put the box on the active Space with this number, fully visible, and start the timer.
        case show(String)
        /// Keep the box up with no number in it, and start the timer again.
        case blank
        /// Make the box invisible at once, ending a fade that is under way, and stop the timer.
        case hideNow
        /// Fade the box out over `fadeTime`.
        case fadeOut
    }

    /// Seconds a number stays up.
    public static let showTime = 0.6
    /// Seconds the box takes to fade out.
    public static let fadeTime = 0.2

    /// Whether a number, or the blank box between two switches, is up and not yet fading. Kept here because the
    /// panel cannot be asked: a window's alpha does not say how far a fade has got.
    /// See docs/research/panels.md "Setting alpha through the animator ends a fade that is under way".
    public private(set) var isShowing = false

    public init() {}

    /// Whether the box is a window on every Space, as against one that stays on the Space it was shown on.
    public static func staysOnAllSpaces(_ settings: SpaceSettings) -> Bool {
        !settings.isSmooth
    }

    public mutating func effect(of event: Event, settings: SpaceSettings) -> Effect? {
        guard settings.showsNumber else {
            defer { isShowing = false }
            return isShowing ? .hideNow : nil
        }
        switch event {
        case .willSwitch:
            // A box on one Space is left behind by the switch, number and all.
            guard Self.staysOnAllSpaces(settings) else { return nil }
            // The old number must be gone before the new Space is on screen. A box that is fading goes at once.
            return isShowing ? .blank : .hideNow
        case .didSwitch(let index, let isMissionControlOpen):
            guard !isMissionControlOpen else { return nil }
            isShowing = true
            return .show(String(index + 1))
        case .timerFired:
            guard isShowing else { return nil }
            isShowing = false
            return .fadeOut
        case .settingsChanged:
            return nil
        }
    }
}
