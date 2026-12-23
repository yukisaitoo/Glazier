import CoreGraphics
import DesktopModel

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
    /// Mission Control, App Exposé or Show Desktop is up.
    case missionControlIsUp

    /// Whether the user asked for something that could not be done, and should hear so.
    var isFailure: Bool { self == .notSnappable || self == .noAnswer }
}

/// One snap of one window to a layout, asked for by a shortcut or by letting a dragged window go, with what was read
/// on the main thread when it was asked for.
struct SnapRequest: Sendable {
    let windowID: CGWindowID
    let layout: SnapLayout
    /// The display to snap on, for a window dragged to an edge of it. Nil for the display the window is on.
    var display: DesktopDisplay?
    let displays: [DesktopDisplay]
    let cyclesSizes: Bool
    let bundleIdentifier: String?
    /// Whether VoiceOver or Switch Control is running.
    let assistiveTechnologyIsOn: Bool

    /// Reads the window, works out where the snap puts it, writes that, and notes in `history` where the window
    /// ended. Every call on `window` waits for the window's app, so this runs off the main thread.
    func run(on window: some SnapWindow, history: SnapHistory) -> SnapOutcome {
        guard let reading = window.reading() else { return .noAnswer }
        let before = reading.frame
        let last = history.last(of: windowID, nowAt: before)
        // A sheet belongs to its window and cannot be placed by itself.
        guard reading.role != "AXSheet", let display = display ?? SnapFrameResolver.display(of: before, among: displays) else {
            return .notSnappable
        }
        let fraction = SnapRepeatPolicy.fraction(for: layout, after: last, cyclesSizes: cyclesSizes)
        let target = SnapFrameResolver.frame(of: layout, taking: fraction, in: display.visibleFrame)
        guard target != before else {
            history.record(layout, endingAt: before, from: before, for: windowID)
            return .alreadyThere
        }
        // A system dialog may report a size that can be set and then ignore it.
        // See docs/research/accessibility.md "A system dialog may say its size can be set and then ignore the write".
        let isFixedSize = reading.subrole == "AXSystemDialog" || (target.size != before.size && !window.isResizable())
        let restoresFlag = EnhancedUserInterfacePolicy.restores(
            bundleIdentifier: bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn)
        let after = window.withEnhancedUserInterfaceOff(restoresFlag: restoresFlag) {
            FrameWriter.place(window, in: target, from: before, bounds: display.visibleFrame, isFixedSize: isFixedSize)
        }
        guard let after else { return .noAnswer }
        history.record(layout, endingAt: after, from: before, for: windowID)
        return .placed(after)
    }
}
