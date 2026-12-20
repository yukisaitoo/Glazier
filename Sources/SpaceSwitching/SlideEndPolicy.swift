/// When the Dock's slide to another Space counts as over, from repeated readings of whether the display is
/// animating. macOS announces neither end of the slide, so the readings are taken one after another from the moment
/// a switch lands. See docs/research/spaces.md "A switch lands before the Dock's slide is over".
public struct SlideEndPolicy: Equatable, Sendable {
    /// How long a display that is not animating is given to start, before it is taken that there is no slide.
    public static let startGrace = Duration.milliseconds(100)
    /// The longest a slide is waited for.
    public static let longestWait = Duration.milliseconds(1500)

    public private(set) var hasSeenAnimation = false

    public init() {}

    /// `elapsed` is the time since the switch landed.
    public mutating func isOver(isAnimating: Bool, after elapsed: Duration) -> Bool {
        if isAnimating { hasSeenAnimation = true }
        if elapsed >= Self.longestWait { return true }
        return !isAnimating && (hasSeenAnimation || elapsed >= Self.startGrace)
    }
}
