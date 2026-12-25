import CoreGraphics
import DesktopModel

/// One snap of one window to a layout, asked for by a shortcut or by letting a dragged window go, with what was read
/// on the main thread when it was asked for.
struct SnapRequest: Sendable {
    let windowID: CGWindowID
    /// The background tabs of the window's app, as for `SnapHistory`.
    var tabs: [CGWindowID] = []
    let layout: SnapLayout
    /// The display to snap on, for a window dragged to an edge of it. Nil for the display the window is on.
    var display: DesktopDisplay?
    let displays: [DesktopDisplay]
    let cyclesSizes: Bool
    let bundleIdentifier: String?
    /// Whether VoiceOver or Switch Control is running.
    let assistiveTechnologyIsOn: Bool
    /// Whether a dragged window was let go, and not a shortcut pressed.
    var isDrag = false

    /// Reads the window, works out where the snap puts it, writes that, and notes in `history` where the window
    /// ended. Every call on `window` waits for the window's app, so this runs off the main thread.
    func run(on window: some SnapWindow, history: SnapHistory) -> SnapReport {
        var report = report(.noAnswer)
        guard let reading = window.reading() else { return report }
        let before = reading.frame
        report.before = before
        let last = history.last(of: windowID, tabs: tabs, nowAt: before)
        // A sheet belongs to its window and cannot be placed by itself.
        guard reading.role != "AXSheet", let display = display ?? SnapFrameResolver.display(of: before, among: displays) else {
            report.outcome = .notSnappable
            return report
        }
        let fraction = SnapRepeatPolicy.fraction(for: layout, after: last, cyclesSizes: cyclesSizes)
        let target = SnapFrameResolver.frame(of: layout, taking: fraction, in: display.visibleFrame)
        report.target = target
        guard target != before else {
            history.record(layout, endingAt: before, from: before, for: windowID, tabs: tabs)
            report.outcome = .alreadyThere
            return report
        }
        // A system dialog may report a size that can be set and then ignore it.
        // See docs/research/windows.md "A system dialog may say its size can be set and then ignore the write".
        report.isFixedSize = reading.subrole == "AXSystemDialog" || (target.size != before.size && !window.isResizable())
        let restoresFlag = EnhancedUserInterfacePolicy.restores(
            bundleIdentifier: bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn)
        let after = window.withEnhancedUserInterfaceOff(restoresFlag: restoresFlag) {
            FrameWriter.place(window, in: target, from: before, bounds: display.visibleFrame, isFixedSize: report.isFixedSize)
        }
        guard let after else { return report }
        // Not told by the frame alone: a window at its smallest size takes the write and stays as it is.
        guard after != before || !window.refusedEveryWrite else {
            report.outcome = .refused
            return report
        }
        history.record(layout, endingAt: after, from: before, for: windowID, tabs: tabs)
        report.outcome = .placed(after)
        return report
    }

    /// A report of this request with nothing read yet.
    func report(_ outcome: SnapOutcome) -> SnapReport {
        SnapReport(layout: layout, isDrag: isDrag, windowID: windowID, bundleIdentifier: bundleIdentifier, outcome: outcome)
    }
}
