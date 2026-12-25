import CoreGraphics
import Synchronization

/// What the main thread and the click tap share: the map of the panel, and the policy that remembers which
/// buttons are down. The main thread holds the lock only to store a new map, so the tap thread never waits on
/// work the main thread is doing.
final class ClickTapState: Sendable {
    private struct State {
        var map = PointerMap()
        var policy = PointerPolicy()
    }

    private let state = Mutex(State())

    /// `map` is in the coordinates of `CGEvent.location`: from the top left of the main display. The click tap places a
    /// click with it, without asking the main thread anything.
    /// Called on the main thread with every change to where the panel or a tile is, and with a closed map when
    /// the panel goes. A closed map also forgets which buttons are down: the tap is off from then on, so their
    /// coming up is never seen, and a button remembered as down would swallow the end of another app's drag at
    /// the next showing.
    func publish(_ map: PointerMap) {
        state.withLock {
            $0.map = map
            if !map.isOpen { $0.policy = PointerPolicy() }
        }
    }

    /// Called on the tap thread for each button event.
    func decide(_ event: PointerPolicy.Event, at point: CGPoint) -> PointerPolicy.Verdict {
        state.withLock { $0.policy.handle(event, at: point, map: $0.map) }
    }
}
