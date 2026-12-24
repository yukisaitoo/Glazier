import CoreGraphics
import Testing
@testable import WindowTracking

/// A window the app itself says is gone. The WindowServer reports such a close much later or never, so this is how most
/// closes reach the model. The app's word comes on two ways, by a probe after an order-out and by a destroyed element.
struct WindowEventReducerConfirmedCloseTests {
    private static let pid: pid_t = 681, otherPid: pid_t = 15690
    private static let front: CGWindowID = 10, other: CGWindowID = 20, next: CGWindowID = 11

    /// The front window, another app's window behind it, and behind that the front app's next one.
    private func state() -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = [trackedWindow(Self.front, Self.pid, order: 0), trackedWindow(Self.other, Self.otherPid, order: 1),
                         trackedWindow(Self.next, Self.pid, order: 2)]
        state.frontmostPid = Self.pid
        state.visibleSpaces = [1]
        return state
    }

    private func confirmations(of wid: CGWindowID) -> [ReducerInput] {
        [.livenessConfirmedDead(wid: wid), .axElementReconciled(wid: wid, verdict: .confirmedClosed)]
    }

    @Test func theWindowGoesAndItsAppsNextWindowTakesTheFront() {
        for input in confirmations(of: Self.front) {
            var state = state()
            let effects = WindowEventReducer.reduce(&state, input)
            #expect(effects.contains(.removeWindow(Self.front)), "\(input)")
            #expect(state.window(Self.front)?.lifecycle == .confirmedClosed, "\(input)")
            #expect(effects.contains(.applyFocus(Self.next)), "\(input)")
            #expect(state.window(Self.next)?.lastFocusOrder == 0, "\(input)")
        }
    }

    @Test func aWindowBehindTheFrontGoesWithoutMovingTheFocus() {
        for input in confirmations(of: Self.next) {
            var state = state()
            let effects = WindowEventReducer.reduce(&state, input)
            #expect(effects.contains(.removeWindow(Self.next)), "\(input)")
            #expect(!effects.contains { if case .applyFocus = $0 { true } else { false } }, "\(input)")
            #expect(state.mruFrontWid == Self.front, "\(input)")
        }
    }

    @Test func aWindowThatIsNotTrackedIsNoNews() {
        for input in confirmations(of: 999) {
            var state = state()
            #expect(WindowEventReducer.reduce(&state, input).isEmpty, "\(input)")
        }
    }
}
