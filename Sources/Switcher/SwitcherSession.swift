import CoreGraphics
import Foundation

/// One opening of the switcher, from the key that asked for it to the panel's end.
public struct SwitcherSession: Equatable, Sendable {
    public enum Ending: Equatable, Sendable {
        /// Mission Control or App Exposé was up, so the panel never came up.
        case refused
        /// The panel went with no window picked.
        case closed
        /// This window was asked to come forward. The reason is nil for a click.
        case picked(CGWindowID, bundleIdentifier: String?, reason: SwitcherKeyPolicy.PickReason?)
    }

    /// The system's uptime when the key was heard on the main thread.
    let start: TimeInterval
    /// How many windows the panel had when it was shown.
    public private(set) var windows = 0
    /// From the key to the panel being made visible. Nil when it went before that: a quick press picks sooner.
    public private(set) var secondsUntilShown: TimeInterval?
    /// How many of the pictures in view had not landed when the panel was shown.
    public private(set) var missingPictures = 0
    public internal(set) var ending = Ending.closed

    init(start: TimeInterval) {
        self.start = start
    }

    mutating func shown(at time: TimeInterval, windows: Int, missingPictures: Int) {
        (secondsUntilShown, self.windows, self.missingPictures) = (time - start, windows, missingPictures)
    }
}
