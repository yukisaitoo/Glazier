import AppKit
import DesktopModel
import Input

/// Drag to snap: a window dragged to the top or a side edge of a display shows where it will land, and lands
/// there when it is let go. `DragTracker` watches the pointer on the tap thread, `DragSnapPolicy` decides, and
/// this carries it out on the main thread.
@MainActor
public final class DragSnapper {
    private let taps: EventTapService
    private let snapper: Snapper
    private var tap: EventTapService.Tap?
    private let inbox = DragInbox()
    private let preview = SnapPreviewPanel()
    private var policy = DragSnapPolicy()
    /// As they were when the button last went down.
    private var displays: [DesktopDisplay] = []
    private var pressedWindow: CGWindowID = 0
    /// Whether a snapped window that is dragged away gets its earlier size back.
    public var restoresSize: Bool

    /// Nil when macOS will not create the tap, which listens to the left mouse button and swallows nothing.
    public init?(taps: EventTapService, snapper: Snapper, restoresSize: Bool) {
        (self.taps, self.snapper, self.restoresSize) = (taps, snapper, restoresSize)
        let tracker = DragTracker()
        let events = [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        tap = taps.add(at: .cgSessionEventTap, events: events, canSwallow: false) { [inbox, weak self] type, event in
            guard let sample = tracker.sample(type, event), inbox.add(sample) else { return event }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.drain() } }
            return event
        }
        guard tap != nil else { return nil }
    }

    public func stop() {
        tap.map(taps.remove)
        tap = nil
        preview.hide()
    }

    private func drain() {
        for sample in inbox.drain() {
            switch sample.kind {
            case .down: run(policy.effects(of: .mouseDown(press(sample)), displays: displays))
            case .dragged: run(policy.effects(of: .dragged(sample.point, sample.motion), displays: displays))
            case .upped: run(policy.effects(of: .mouseUp(sample.point, sample.motion), displays: displays))
            }
        }
    }

    /// The window the button went down on, if it is one that may be snapped: tracked, and not in full screen.
    private func press(_ sample: DragSample) -> DragSnapPolicy.Press? {
        displays = Desktop.displays
        pressedWindow = sample.windowID
        guard !sample.missionControlIsUp, let frame = sample.frame, let window = Desktop.window(sample.windowID),
            !window.isFullscreen else { return nil }
        return DragSnapPolicy.Press(windowID: sample.windowID, frame: frame, point: sample.point)
    }

    private func run(_ effects: [DragSnapPolicy.Effect]) {
        for effect in effects {
            switch effect {
            case .dragBegan(let press):
                if restoresSize { snapper.giveBackSize(to: press) }
            case .forgetSnap(let windowID):
                snapper.forgetSnap(of: windowID)
            case .showPreview(let area):
                preview.show(SnapFrameResolver.frame(of: area.layout, taking: .half, in: area.display.visibleFrame), under: pressedWindow)
            case .hidePreview:
                preview.hide()
            case .snap(let windowID, let area):
                guard let window = Desktop.window(windowID) else { continue }
                // A drag gives the area's own size and never the next of the cycle.
                snapper.snap(window, to: area.layout, on: area.display, cyclesSizes: false) { _ in }
            }
        }
    }
}
