#if DEBUG
import AppKit
import DesktopModel
import os
import Snapping

/// Starts window tracking in this short-lived process and moves one window of another process: to a plain frame
/// through `Desktop.act(on:)` once and then five times at once, and then through `Snapper` to each layout, as the
/// snapping feature does, the left half four times over. It reports where the window ended according to
/// Accessibility, the window server and the model, and whether the front app or the window's place in the stack
/// changed. Run through `scripts/probe-snap.sh`, on the fixture's window.
/// It writes `snap probe:` lines to the log, so the engine's lines around each step can be counted.
@MainActor
enum SnapProbe {
    typealias Frame = WindowFrame

    struct Placement: Encodable {
        var requested: Frame
        /// What Accessibility gave as the frame at the end of the block, off the main thread.
        var reported: Frame?
        var millisecondsToReport = 0.0
        /// Read once the window has kept still.
        var windowServer: Frame?
        var model: Frame?
        /// How often `Desktop.observe` said the windows changed, from the request to that reading.
        var modelChanges = 0
    }

    struct Burst: Encodable {
        var requested: [Frame] = []
        /// The frames the blocks that ran reported, in the order they ran. A request replaced while it waited reports nothing.
        var reported: [Frame?] = []
        var windowServer: Frame?
        var model: Frame?
        var modelChanges = 0
        var endedAtTheLastRequest = false
    }

    /// One snap to a layout, as the feature makes it.
    struct LayoutSnap: Encodable {
        var layout: String
        /// How `Snapper` said it ended.
        var outcome = "not tracked"
        /// The layout's frame for a window that takes any size, worked out here from the visible frame.
        var expected: Frame
        /// The frame `Snapper` says it asked for, which the record of everyday use has too. The same as `expected`.
        var asked: Frame?
        var reported: Frame?
        /// Read once the window has kept still.
        var windowServer: Frame?
        var tookTheLayoutsFrame = false
        var isOnItsDisplay = false
    }

    struct Result: Encodable {
        var started = false
        var secondsUntilTracked: Double?
        var visibleFrame: Frame?
        var frameBefore: Frame?
        var frontmostBefore = ""
        var frontmostAfter = ""
        /// 0 is the frontmost normal window on screen.
        var stackIndexBefore: Int?
        var stackIndexAfter: Int?
        var single: Placement?
        var burst: Burst?
        /// The left half four times, which cycles its width, then the other layouts, then fill once more.
        var layouts: [LayoutSnap] = []
        var errors: [String] = []
    }

    private static let snapper = Snapper()
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "probe")

    static func run(windowID: CGWindowID, pid: pid_t, untilOwnerIsBack: Bool) async -> Result {
        var result = Result()
        result.started = Desktop.start()
        guard result.started else { return result }
        // The first inventory is over before the window comes up, so that the window is not up for it and the log around
        // each step holds what the step caused and not the start-up.
        await DesktopModelProbe.settle()
        // Somebody may have come back during those seconds.
        if untilOwnerIsBack, !(await ProbeRun.current.waitUntilAway()) { return result }
        ProbeRun.current.showFixture(pid, untilOwnerIsBack: untilOwnerIsBack)
        guard let waited = await waitUntilTracked(windowID), let before = Desktop.window(windowID)?.frame,
            let display = Desktop.displays.first(where: { $0.frame.intersects(before) })
        else {
            result.errors.append("window \(windowID) was not tracked with a frame on a display within eight seconds")
            return result
        }
        result.secondsUntilTracked = waited
        result.visibleFrame = Frame(display.visibleFrame)
        result.frameBefore = Frame(before)
        result.frontmostBefore = SystemReading.frontmostApp()
        result.stackIndexBefore = stackIndex(of: windowID)
        result.single = await placeOnce(windowID, in: display.visibleFrame)
        result.burst = await placeFiveAtOnce(windowID, in: display.visibleFrame)
        result.layouts = await snapToEachLayout(windowID, in: display.visibleFrame)
        result.frontmostAfter = SystemReading.frontmostApp()
        result.stackIndexAfter = stackIndex(of: windowID)
        return result
    }

    /// The window is tracked from its app's first answer about it. Seconds waited, or nil after eight.
    private static func waitUntilTracked(_ windowID: CGWindowID) async -> Double? {
        for step in 0..<160 where !ProbeRun.current.ownerIsBack {
            // The block does nothing: `act` is asked only whether the window has its element yet.
            if Desktop.window(windowID)?.frame != nil, Desktop.act(on: windowID, { _ in }) { return Double(step) / 20 }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }

    /// Writes `target` as it is, off the main thread. `report` gets the frame the window ended with, or nil when its
    /// app did not answer. It is not called for a request that a newer one for the same window replaced before it
    /// began. False, with nothing done, when the window is not tracked.
    @discardableResult
    private static func place(
        _ windowID: CGWindowID, at target: CGRect, then report: @escaping @MainActor @Sendable (CGRect?) -> Void
    ) -> Bool {
        Desktop.act(on: windowID) { window in
            // macOS limits a window's size to the display it is on, so the size is written before the move and again
            // after it. See docs/research/windows.md "A window's size depends on whether size or position is written first".
            window.setSize(target.size)
            window.setPosition(target.origin)
            window.setSize(target.size)
            let result = window.frame()
            Task { @MainActor in report(result) }
        }
    }

    private static func placeOnce(_ windowID: CGWindowID, in visible: CGRect) async -> Placement {
        let target = CGRect(x: visible.minX + 60, y: visible.minY + 60, width: 520, height: 380)
        var placement = Placement(requested: Frame(target))
        var changes = 0
        let observation = Desktop.observe { if $0 == .windows { changes += 1 } }
        defer { Desktop.stopObserving(observation) }
        log.info("snap probe: single begins")
        let clock = ContinuousClock(), began = clock.now
        let reported: CGRect? = await withCheckedContinuation { continuation in
            if !place(windowID, at: target, then: { continuation.resume(returning: $0) }) { continuation.resume(returning: nil) }
        }
        let took = clock.now - began
        placement.millisecondsToReport = Double(took.components.attoseconds) / 1e15 + Double(took.components.seconds) * 1000
        placement.reported = reported.map(Frame.init)
        let atRest = await SystemReading.windowFrameAtRest(of: windowID)
        for _ in 0..<50 where Desktop.window(windowID)?.frame != atRest { try? await Task.sleep(for: .milliseconds(10)) }
        log.info("snap probe: single ends")
        placement.windowServer = atRest.map(Frame.init)
        placement.model = Desktop.window(windowID)?.frame.map(Frame.init)
        placement.modelChanges = changes
        return placement
    }

    private static func placeFiveAtOnce(_ windowID: CGWindowID, in visible: CGRect) async -> Burst {
        let targets = (0..<5).map { step in
            let offset = CGFloat(step)
            let origin = CGPoint(x: visible.minX + 100 + 30 * offset, y: visible.minY + 100 + 20 * offset)
            return CGRect(origin: origin, size: CGSize(width: 400 + 10 * offset, height: 300 + 10 * offset))
        }
        var burst = Burst(requested: targets.map(Frame.init))
        var changes = 0
        var reported: [Frame?] = []
        let observation = Desktop.observe { if $0 == .windows { changes += 1 } }
        defer { Desktop.stopObserving(observation) }
        log.info("snap probe: burst begins")
        for target in targets { place(windowID, at: target) { reported.append($0.map(Frame.init)) } }
        // The first and the last request run. The ones between were replaced while they waited.
        for _ in 0..<100 where reported.count < 2 { try? await Task.sleep(for: .milliseconds(10)) }
        let atRest = await SystemReading.windowFrameAtRest(of: windowID)
        log.info("snap probe: burst ends")
        burst.reported = reported
        burst.windowServer = atRest.map(Frame.init)
        burst.model = Desktop.window(windowID)?.frame.map(Frame.init)
        burst.modelChanges = changes
        burst.endedAtTheLastRequest = burst.windowServer == burst.requested.last
        return burst
    }

    private static func snapToEachLayout(_ windowID: CGWindowID, in visible: CGRect) async -> [LayoutSnap] {
        let (width, height) = (visible.width, visible.height)
        func left(_ part: CGFloat) -> CGRect {
            CGRect(x: visible.minX, y: visible.minY, width: (width * part).rounded(.down), height: height)
        }
        let half = (width / 2).rounded(.down), halfHeight = (height / 2).rounded(.down)
        let right = CGRect(x: visible.maxX - half, y: visible.minY, width: half, height: height)
        let top = CGRect(x: visible.minX, y: visible.minY, width: width, height: halfHeight)
        let bottom = CGRect(x: visible.minX, y: visible.maxY - halfHeight, width: width, height: halfHeight)
        let steps: [(layout: SnapLayout, snap: LayoutSnap)] = [
            (.leftHalf, LayoutSnap(layout: "left half", expected: Frame(left(1 / 2)))),
            (.leftHalf, LayoutSnap(layout: "left half again", expected: Frame(left(2 / 3)))),
            (.leftHalf, LayoutSnap(layout: "left half a third time", expected: Frame(left(1 / 3)))),
            (.leftHalf, LayoutSnap(layout: "left half a fourth time", expected: Frame(left(1 / 2)))),
            (.rightHalf, LayoutSnap(layout: "right half", expected: Frame(right))),
            (.topHalf, LayoutSnap(layout: "top half", expected: Frame(top))),
            (.bottomHalf, LayoutSnap(layout: "bottom half", expected: Frame(bottom))),
            (.fill, LayoutSnap(layout: "fill", expected: Frame(visible))),
            (.fill, LayoutSnap(layout: "fill again", expected: Frame(visible)))
        ]
        var snaps: [LayoutSnap] = []
        for (layout, step) in steps where !ProbeRun.current.ownerIsBack {
            var snap = step
            let report: SnapReport? = await withCheckedContinuation { continuation in
                guard let window = Desktop.window(windowID) else { return continuation.resume(returning: nil) }
                snapper.snap(window, to: layout, cyclesSizes: true) { continuation.resume(returning: $0) }
            }
            snap.asked = report?.target.map(Frame.init)
            let outcome = report?.outcome
            if let outcome { snap.outcome = String(describing: outcome).components(separatedBy: "(").first ?? "" }
            if case .placed(let frame) = outcome { snap.reported = Frame(frame) }
            let atRest = await SystemReading.windowFrameAtRest(of: windowID)
            snap.windowServer = atRest.map(Frame.init)
            snap.tookTheLayoutsFrame = snap.windowServer == snap.expected
            snap.isOnItsDisplay = atRest.map(visible.contains) ?? false
            snaps.append(snap)
        }
        return snaps
    }

    private static func stackIndex(of windowID: CGWindowID) -> Int? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let all = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return all.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
            .firstIndex { ($0[kCGWindowNumber as String] as? CGWindowID) == windowID }
    }
}
#endif
