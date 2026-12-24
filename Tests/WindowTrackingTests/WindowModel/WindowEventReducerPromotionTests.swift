import CoreGraphics
import Testing
@testable import WindowTracking

/// When an untracked window came on screen, kept for the moment its discovery lands.
/// docs/window-tracking/focus.md "Only two things may move a window to the front of the order".
struct WindowEventReducerPromotionTests {
    private static let pid: pid_t = 4711
    private static let shown: CGWindowID = 5002

    private func state() -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = [trackedWindow(5001, Self.pid, order: 0)]
        state.visibleSpaces = [1]
        state.frontmostPid = Self.pid
        return state
    }

    @Test(arguments: [true, false])
    func aWindowMovedOrResizedBeforeItIsShownKeepsTheTimeItWasShown(isResize: Bool) {
        var state = state()
        let geometry = ReducerInput.windowMovedOrResized(wid: Self.shown, resized: isResize, inSpaceTransition: false)
        #expect(WindowEventReducer.reduce(&state, geometry) == [.discoverWindow(wid: Self.shown)])
        #expect(state.carried.pendingFocusPromotion[Self.shown] == nil)
        _ = WindowEventReducer.reduce(&state, .windowOrderedIn(wid: Self.shown, now: 100, inSpaceTransition: false))
        #expect(state.carried.pendingFocusPromotion[Self.shown] == .circumstantial(at: 100, frontmostPid: Self.pid))
    }

    @Test func aLaterShowingDoesNotMoveTheTime() {
        var state = state()
        for now in [100.0, 200] {
            _ = WindowEventReducer.reduce(&state, .windowOrderedIn(wid: Self.shown, now: now, inSpaceTransition: false))
        }
        #expect(state.carried.pendingFocusPromotion[Self.shown] == .circumstantial(at: 100, frontmostPid: Self.pid))
    }
}
