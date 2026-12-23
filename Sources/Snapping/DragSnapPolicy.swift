import CoreGraphics
import DesktopModel

/// What a drag of a window does, from the button going down to its coming up. It is told what the pointer and
/// the window did and answers with what to do. Points and frames have their origin at the top left of the main display.
struct DragSnapPolicy {
    /// A window the button went down on, and that may be snapped.
    struct Press: Equatable, Sendable {
        let windowID: CGWindowID
        /// Where the window was when the button went down.
        let frame: CGRect
        let point: CGPoint
    }

    enum Event {
        /// Nil when there is nothing to snap under the pointer: no window, one that is full screen or not
        /// tracked, or Mission Control is up.
        case mouseDown(Press?)
        /// With what the window has done since the button went down.
        case dragged(CGPoint, DragMotion)
        case mouseUp(CGPoint, DragMotion)
    }

    enum Effect: Equatable {
        /// The window has begun to move with the pointer.
        case dragBegan(Press)
        /// The window was resized by hand, so it is no longer where a snap left it.
        case forgetSnap(CGWindowID)
        /// With the window the preview goes under.
        case showPreview(SnapArea, under: CGWindowID)
        case hidePreview
        case snap(CGWindowID, SnapArea)
    }

    private enum Phase {
        case idle
        case pressed(Press)
        /// With the area whose preview is showing.
        case moving(Press, SnapArea?)
    }

    private var phase = Phase.idle

    mutating func effects(of event: Event, displays: [DesktopDisplay]) -> [Effect] {
        switch (event, phase) {
        case (.mouseDown(let press), .moving(_, .some)):
            // The button came up without this being told: the preview of that drag is still showing.
            phase = press.map(Phase.pressed) ?? .idle
            return [.hidePreview]
        case (.mouseDown(let press), _):
            phase = press.map(Phase.pressed) ?? .idle
            return []
        case (.dragged(_, .resize), .pressed(let press)), (.mouseUp(_, .resize), .pressed(let press)):
            phase = .idle
            return [.forgetSnap(press.windowID)]
        case (.dragged(let point, let motion), .pressed(let press)) where motion.isMove:
            phase = .moving(press, nil)
            return [.dragBegan(press)] + previewEffects(at: point, displays)
        case (.dragged(let point, _), .moving):
            return previewEffects(at: point, displays)
        case (.mouseUp(let point, let motion), .pressed(let press)):
            // A flick can end before any drag event has shown the window moving. One that changed the window's
            // size on the way is left alone.
            phase = .idle
            guard motion == .move else { return [] }
            let area = SnapAreaResolver.area(at: point, on: displays)
            return [.dragBegan(press)] + (area.map { [.snap(press.windowID, $0)] } ?? [])
        case (.mouseUp(let point, _), .moving(let press, let shown)):
            // Worked out again where the button came up: the last drag event may have been some way back.
            phase = .idle
            let area = SnapAreaResolver.area(at: point, on: displays)
            return (shown == nil ? [] : [.hidePreview]) + (area.map { [.snap(press.windowID, $0)] } ?? [])
        default:
            return []
        }
    }

    private mutating func previewEffects(at point: CGPoint, _ displays: [DesktopDisplay]) -> [Effect] {
        guard case .moving(let press, let shown) = phase else { return [] }
        let area = SnapAreaResolver.area(at: point, on: displays)
        guard area != shown else { return [] }
        phase = .moving(press, area)
        return [area.map { .showPreview($0, under: press.windowID) } ?? .hidePreview]
    }
}
