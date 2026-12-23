import CoreGraphics
import DesktopModel

/// What a mouse button does while a panel of windows is up: whether the press reaches the app under the pointer, and
/// what the panel does with it. It decides from the event and the `PointerMap` alone. The switcher asks it on the tap
/// thread, for every button anywhere on screen. A Dock preview asks it on the main thread, for the left button on its
/// own view, and has no use for what it says of swallowing.
///
/// A button coming up is swallowed exactly when its going down was. An up whose down was never seen ends a drag
/// that began in another app before the panel showed, and swallowing it would leave what is being dragged stuck
/// to the pointer.
struct PointerPolicy: Equatable, Sendable {
    enum Button: Hashable, Sendable {
        case left
        case right
        /// The middle button, and any further one.
        case other
    }

    enum Event: Equatable, Sendable {
        case down(Button)
        case upped(Button)

        /// Nil for an event that is no button going down or coming up.
        init?(_ type: CGEventType) {
            switch type {
            case .leftMouseDown: self = .down(.left)
            case .leftMouseUp: self = .upped(.left)
            case .rightMouseDown: self = .down(.right)
            case .rightMouseUp: self = .upped(.right)
            case .otherMouseDown: self = .down(.other)
            case .otherMouseUp: self = .upped(.other)
            default: return nil
            }
        }
    }

    enum Effect: Equatable, Sendable {
        /// The left button went down and came up on the tile of this window.
        case pick(CGWindowID)
        /// The left button went down and came up outside the panel.
        case close
        /// The left button went down and came up on this window button of the tile of this window.
        case command(DesktopWindow.Command, CGWindowID)
    }

    struct Verdict: Equatable, Sendable {
        /// True: the event stops here. False: it goes on to whatever is under the pointer.
        let swallows: Bool
        var effect: Effect?

        static let pass = Verdict(swallows: false)
        static let swallow = Verdict(swallows: true)
    }

    /// Where each button went down, for the buttons whose down was swallowed and has not come up yet.
    private var held: [Button: PointerMap.Place] = [:]

    mutating func handle(_ event: Event, at point: CGPoint, map: PointerMap) -> Verdict {
        switch event {
        case .down(let button):
            held[button] = nil
            guard map.isOpen else { return .pass }
            let place = map.place(of: point)
            // A right click outside is kept from the app behind, which would open a menu under the switcher. On
            // the panel it passes: nothing there answers it.
            guard button != .right || place == .outside else { return .pass }
            held[button] = place
            return .swallow
        case .upped(let button):
            guard let pressed = held.removeValue(forKey: button) else { return .pass }
            guard button == .left, map.isOpen else { return .swallow }
            // A press acts only where it began: on the same tile, the same button, or outside as it began.
            guard pressed == map.place(of: point) else { return .swallow }
            return Verdict(swallows: true, effect: Self.effect(ofClickOn: pressed))
        }
    }

    private static func effect(ofClickOn place: PointerMap.Place) -> Effect? {
        switch place {
        case .outside: .close
        case .tile(let windowID): .pick(windowID)
        case .button(let command, let windowID): .command(command, windowID)
        case .panel: nil
        }
    }
}
