import CoreGraphics

/// How a snap ended.
public enum SnapOutcome: Equatable, Sendable {
    /// The window was moved, and is at this frame. It is the app's choice and may not be the layout's.
    case placed(CGRect)
    /// The window was at the layout's frame already.
    case alreadyThere
    /// The window is a sheet, or has no frame, or there is no display.
    case notSnappable
    /// The window's app did not answer.
    case noAnswer
    /// The window's app answered, and refused to move or resize it.
    case refused
    /// Mission Control, App Exposé or Show Desktop is up.
    case missionControlIsUp
    /// The user has not been in a window that can be snapped.
    case noWindow
    /// The window is in full screen, and is left alone.
    case fullScreen
    /// The window is not tracked, or its app has not answered for it yet.
    case notTracked

    /// Whether the user asked for something that could not be done, and should hear so.
    var isFailure: Bool {
        switch self {
        case .notSnappable, .noAnswer, .refused, .noWindow, .notTracked: true
        case .placed, .alreadyThere, .missionControlIsUp, .fullScreen: false
        }
    }
}

/// One snap from request to end, with what was read and decided on the way. Frames have their origin at the top left
/// of the main display.
public struct SnapReport: Equatable, Sendable {
    public let layout: SnapLayout
    /// Whether a dragged window was let go at an edge, and not a shortcut pressed.
    public let isDrag: Bool
    public var windowID: CGWindowID?
    public var bundleIdentifier: String?
    /// Where the window was. Nil when it was never read.
    public var before: CGRect?
    /// The layout's frame. Nil when it was never worked out.
    public var target: CGRect?
    /// Whether the window was only moved, because its size cannot be set.
    public var isFixedSize = false
    public var outcome: SnapOutcome
    /// From the request to the end, the wait for the window's app included.
    public var seconds = 0.0
}
