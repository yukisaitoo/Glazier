#if DEBUG
import AppKit
import DesktopModel
import Input
import Synchronization

/// Listens to the left mouse button and to drags for a while, with window tracking running, and writes out for
/// each press that moved the pointer what the model knew of the window under it and when. It answers what drag to
/// snap needs to know before it is built: whether the event names its window, whether the model hears the
/// window's moves while it is dragged, and how far behind the model is when the button comes up.
/// It moves nothing, shows nothing and swallows no event: whoever runs it drags a window themselves.
/// Run through `scripts/probe-drag-watch.sh`.
@MainActor
enum DragWatchProbe {
    typealias Frame = WindowMoveProbe.Frame

    struct Drag: Encodable {
        /// The event's two fields that name a window, at mouse down.
        var windowUnderPointer: UInt32 = 0
        var windowThatCanHandleTheEvent: UInt32 = 0
        /// The frontmost ordinary window at the pointer, from one listing of the windows on screen made on the tap
        /// thread at mouse down, and how long that listing took.
        var windowFromTheWindowList: UInt32 = 0
        var millisecondsForTheWindowList = 0.0
        var isTracked = false
        var app = ""
        var seconds = 0.0
        var dragEvents = 0
        var modelFrameAtMouseDown: Frame?
        /// How often the model's frame for the window changed between mouse down and mouse up.
        var modelUpdates = 0
        /// From the first drag event to the first change of the model's frame.
        var millisecondsToFirstModelUpdate: Double?
        /// The longest wait between two model updates while the pointer was moving, in milliseconds.
        var longestGapBetweenModelUpdates: Double?
        var modelFrameAtMouseUp: Frame?
        var windowServerFrameAtMouseUp: Frame?
        var modelWasBehindAtMouseUp = false
        /// From mouse up until the model held the window server's frame. Nil when it did not within half a second.
        var millisecondsUntilModelCaughtUp: Double?
        var sizeChanged = false
        var originChanged = false
    }

    struct Result: Encodable {
        var started = false
        var tapCreated = false
        var seconds = 0
        var pressesWithoutDrag = 0
        var drags: [Drag] = []
    }

    private enum Kind: Sendable {
        case down
        case dragged
        case upped
    }

    private struct Sample: Sendable {
        let kind: Kind
        let time: Double
        let windowUnderPointer: UInt32
        let windowThatCanHandle: UInt32
        var windowFromList: UInt32 = 0
        var listMilliseconds = 0.0
    }

    /// What the tap thread has seen so far.
    private final class Samples: Sendable {
        let list = Mutex<[Sample]>([])
    }

    /// The press the main thread is following, from its mouse down to its mouse up.
    private struct Press {
        var drag = Drag()
        var windowID: CGWindowID = 0
        var downAt = 0.0
        var lastFrame: CGRect?
        var updateTimes: [Double] = []
    }

    static func run(seconds: Int) async -> Result {
        var result = Result(seconds: seconds)
        result.started = Desktop.start()
        // The first inventory starts a second after `start`.
        try? await Task.sleep(for: .seconds(3))
        let samples = Samples()
        let taps = EventTapService()
        let tap = addTap(to: taps, samples: samples)
        result.tapCreated = tap != nil
        defer { tap.map(taps.remove) }
        var press: Press?
        var handled = 0
        let observation = Desktop.observe { change in
            guard change == .windows, var current = press, let frame = Desktop.window(current.windowID)?.frame,
                frame != current.lastFrame else { return }
            current.lastFrame = frame
            current.updateTimes.append(ProcessInfo.processInfo.systemUptime)
            press = current
        }
        defer { Desktop.stopObserving(observation) }
        NSSound.beep()
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            try? await Task.sleep(for: .milliseconds(5))
            let new = samples.list.withLock { Array($0[handled...]) }
            handled += new.count
            for sample in new {
                switch sample.kind {
                case .down: press = begin(sample)
                case .dragged: press?.drag.dragEvents += 1
                case .upped:
                    guard let finished = press else { continue }
                    press = nil
                    if finished.drag.dragEvents == 0 { result.pressesWithoutDrag += 1 } else {
                        result.drags.append(await finish(finished, upAt: sample.time, samples: samples.list.withLock { $0 }))
                    }
                }
            }
        }
        NSSound.beep()
        return result
    }

    private static func addTap(to taps: EventTapService, samples: Samples) -> EventTapService.Tap? {
        let mask = [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        // The annotated tap: at the plain session tap both of the event's window fields are 0.
        // See docs/research/input.md "A mouse event names its window only at the annotated session tap".
        return taps.add(at: .cgAnnotatedSessionEventTap, events: mask, canSwallow: false) { type, event in
            let kind: Kind? = type == .leftMouseDown ? .down : type == .leftMouseDragged ? .dragged : type == .leftMouseUp ? .upped : nil
            guard let kind else { return event }
            var sample = Sample(
                kind: kind, time: ProcessInfo.processInfo.systemUptime,
                windowUnderPointer: UInt32(truncatingIfNeeded: event.getIntegerValueField(.mouseEventWindowUnderMousePointer)),
                windowThatCanHandle: UInt32(
                    truncatingIfNeeded: event.getIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent)))
            if kind == .down {
                let began = ProcessInfo.processInfo.systemUptime
                sample.windowFromList = frontmostOrdinaryWindow(at: event.location)
                sample.listMilliseconds = (ProcessInfo.processInfo.systemUptime - began) * 1000
            }
            samples.list.withLock { $0.append(sample) }
            return event
        }
    }

    private static func begin(_ sample: Sample) -> Press {
        var press = Press()
        let named = sample.windowThatCanHandle != 0 ? sample.windowThatCanHandle : sample.windowUnderPointer
        press.windowID = named != 0 ? named : sample.windowFromList
        press.drag.windowFromTheWindowList = sample.windowFromList
        press.drag.millisecondsForTheWindowList = sample.listMilliseconds
        press.downAt = sample.time
        press.drag.windowUnderPointer = sample.windowUnderPointer
        press.drag.windowThatCanHandleTheEvent = sample.windowThatCanHandle
        let window = Desktop.window(press.windowID)
        press.drag.isTracked = window != nil
        press.drag.app = window?.bundleIdentifier ?? ""
        press.lastFrame = window?.frame
        press.drag.modelFrameAtMouseDown = window?.frame.map(Frame.init)
        return press
    }

    private static func finish(_ press: Press, upAt: Double, samples: [Sample]) async -> Drag {
        var drag = press.drag
        drag.seconds = upAt - press.downAt
        drag.modelUpdates = press.updateTimes.count
        let firstDrag = samples.first { $0.kind == .dragged && $0.time >= press.downAt }?.time
        if let firstDrag, let firstUpdate = press.updateTimes.first {
            drag.millisecondsToFirstModelUpdate = (firstUpdate - firstDrag) * 1000
        }
        drag.longestGapBetweenModelUpdates = zip(press.updateTimes, press.updateTimes.dropFirst()).map { ($1 - $0) * 1000 }.max()
        let atUp = Desktop.window(press.windowID)?.frame
        let server = windowServerFrame(of: press.windowID)
        drag.modelFrameAtMouseUp = atUp.map(Frame.init)
        drag.windowServerFrameAtMouseUp = server.map(Frame.init)
        drag.modelWasBehindAtMouseUp = atUp != server
        if let before = drag.modelFrameAtMouseDown, let server {
            drag.sizeChanged = before.width != Double(server.width) || before.height != Double(server.height)
            drag.originChanged = before.x != Double(server.minX) || before.y != Double(server.minY)
        }
        for _ in 0..<100 {
            if let now = windowServerFrame(of: press.windowID), Desktop.window(press.windowID)?.frame == now {
                drag.millisecondsUntilModelCaughtUp = (ProcessInfo.processInfo.systemUptime - upAt) * 1000
                break
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return drag
    }

    /// One round trip to the window server, on the calling thread. 0 when no ordinary window is at the point.
    private nonisolated static func frontmostOrdinaryWindow(at point: CGPoint) -> UInt32 {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        let hit = windows.first { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { return false }
            return bounds.contains(point)
        }
        return hit?[kCGWindowNumber as String] as? UInt32 ?? 0
    }

    private static func windowServerFrame(of windowID: CGWindowID) -> CGRect? {
        let listed = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]] ?? []
        return (listed.first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}
#endif
