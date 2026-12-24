/// How one switch of Space ended, for the record of how they do.
public struct SpaceSwitchReport: Equatable, Sendable {
    public enum Way: String, Sendable {
        /// To the Space beside the current one, by a shortcut or a trackpad swipe.
        case step
        /// Straight to the Space of a picked window.
        case jump
    }

    public enum Ending: String, Sendable {
        case landed
        /// A switch landed, on another Space than the one asked for.
        case landedElsewhere
        /// The switch was posted and macOS never announced a change.
        case notAnnounced
        /// There is no Space on that side.
        case atEdge
        /// The switch before had not landed yet.
        case busy
        /// The Spaces could not be read, or macOS did not take the switch.
        case failed
        /// The user went somewhere else before the picked window's Space was reached.
        case overtaken
        /// The picked window is on another Space and going there is left to macOS, which slides.
        case leftToMacOS
    }

    public let way: Way
    public let ending: Ending
    /// The position of the Space it ended on, from the left, starting at 0.
    public var space: Int?
    /// From the switch being posted to its landing.
    public var seconds: Double?
}
