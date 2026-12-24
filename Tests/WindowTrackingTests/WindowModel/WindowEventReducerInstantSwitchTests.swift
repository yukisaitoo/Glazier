import CoreGraphics
import Testing
@testable import WindowTracking

/// What the reducer does with the windows of a Space switch that is over in a frame, and can follow the
/// last one within a tenth of a second. The times themselves are `SpaceTransitionPolicyTests`.
struct WindowEventReducerInstantSwitchTests {
    private static let pid: pid_t = 4711
    private static let tracked: CGWindowID = 5001
    private static let born: CGWindowID = 5002

    /// One window, of the frontmost app, on the one visible Space.
    private func state() -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = [trackedWindow(Self.tracked, Self.pid, order: 0)]
        state.apps[Self.pid] = TrackedApp(
            state: ApplicationState(pid: Self.pid, bundleIdentifier: "com.apple.TextEdit", localizedName: "TextEdit", isHidden: false),
            isActive: true)
        state.visibleSpaces = [1]
        state.frontmostPid = Self.pid
        return state
    }

    @Test func aWindowBornDuringATransitionIsLookedAtWhenItEnds() {
        var state = state()
        #expect(WindowEventReducer.reduce(&state, .windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: true)).isEmpty)
        #expect(WindowEventReducer.reduce(&state, .spaceChangeSettled).contains(.discoverWindow(wid: Self.born)) == false)
        #expect(WindowEventReducer.reduce(&state, .spaceTransitionEnded) == [.discoverWindow(wid: Self.born)])
    }

    @Test func itIsKnownAsNewlyCreatedSoItsArrivalIsNotReadAsAttention() {
        var state = state()
        _ = WindowEventReducer.reduce(&state, .windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: true))
        #expect(!state.carried.recentlyCreated.contains(Self.born))
        _ = WindowEventReducer.reduce(&state, .spaceTransitionEnded)
        #expect(state.carried.recentlyCreated.contains(Self.born))
    }

    @Test func aThrowawayWindowOfTheTransitionIsNeverLookedAt() {
        var state = state()
        _ = WindowEventReducer.reduce(&state, .windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: true))
        _ = WindowEventReducer.reduce(&state, .windowDestroyed(wid: Self.born))
        #expect(WindowEventReducer.reduce(&state, .spaceTransitionEnded).isEmpty)
    }

    @Test func aWindowTrackedInTheMeantimeIsNotLookedAtAgain() {
        var state = state()
        _ = WindowEventReducer.reduce(&state, .windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: true))
        state.windows.append(trackedWindow(Self.born, Self.pid, order: 1))
        #expect(WindowEventReducer.reduce(&state, .spaceTransitionEnded).isEmpty)
    }

    @Test func theEndOfOneTransitionOwesNothingToTheNext() {
        var state = state()
        _ = WindowEventReducer.reduce(&state, .windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: true))
        _ = WindowEventReducer.reduce(&state, .spaceTransitionEnded)
        #expect(WindowEventReducer.reduce(&state, .spaceTransitionEnded).isEmpty)
    }

    @Test func aWindowBornOutsideATransitionIsLookedAtAtOnceAndOnlyOnce() {
        var state = state()
        #expect(WindowEventReducer.reduce(&state, .windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: false))
            == [.discoverWindow(wid: Self.born)])
        #expect(WindowEventReducer.reduce(&state, .spaceTransitionEnded).isEmpty)
    }

    /// The whole course through the runner, which checks the reducer's standing invariants after every step:
    /// an instant switch to Space 2, a window opened there 0.2 seconds later, and its discovery landing.
    @Test func aWindowOpenedRightAfterAnInstantSwitchEndsUpTracked() {
        let runner = TestReducerRunner(initial: state())
        runner.run([
            .input(.spaceTransitionStarted), .setSpaces(visible: [2]),
            .input(.windowCreated(wid: Self.born, now: 10.2, inSpaceTransition: true)),
            .input(.spaceChangeSettled), .input(.spaceTransitionEnded)
        ])
        #expect(runner.requests.contains(.discoverWindow(wid: Self.born)))
        // Tracked with the Space guessed when it was made, and not known to be on screen: the discovery says both.
        runner.run([
            .track(trackedWindow(Self.born, Self.pid, order: 1, spaceIds: [1], isOrderedIn: false)),
            .input(.discoveryLanded(
                wid: Self.born, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false, spaceMembership: .known([2]),
                isOrderedIn: true, tabGroup: .standalone))
        ])
        #expect(runner.state.window(Self.born)?.spaceIds == [2])
        #expect(runner.state.window(Self.born)?.isOrderedIn == true)
        #expect(runner.violations.isEmpty)
    }

    /// With an instant switch the old Space's windows can leave and the new Space's arrive before the Space-change
    /// notification, so none of it is marked as part of a transition.
    @Test func windowsLeavingAndArrivingAheadOfTheSpaceChangeMoveNothingInTheFocusOrder() {
        var state = state()
        // The same app's window on the Space being arrived at.
        state.windows.append(trackedWindow(Self.born, Self.pid, order: 1, spaceIds: [2]))
        let before = state.windows
        _ = WindowEventReducer.reduce(&state, .windowOrderedOut(wid: Self.tracked, inSpaceTransition: false))
        _ = WindowEventReducer.reduce(&state, .windowOrderedIn(wid: Self.born, now: 10, inSpaceTransition: false))
        _ = WindowEventReducer.reduce(&state, .spaceTransitionStarted)
        #expect(state.windows.map(\.wid) == before.map(\.wid))
        #expect(state.windows.map(\.lastFocusOrder) == before.map(\.lastFocusOrder))
    }
}
