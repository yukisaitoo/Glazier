import CoreGraphics
import Testing
@testable import WindowTracking

/// An app whose windows are all phantoms has a windowless placeholder, and an app with a real window has none. Every
/// input that can change the verdict on its last window has to say so. The CGS pass, an order-in and attention are in
/// `WindowEventReducerPhantomTests`.
struct WindowEventReducerPlaceholderTests {
    private static let pid: pid_t = 89789
    private static let wid: CGWindowID = 7
    private static let add = ReducerEffect.addWindowlessPlaceholder(pid: pid), remove = ReducerEffect.removeWindowlessPlaceholder(pid: pid)

    private func state(_ windows: [TrackedWindow]) -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = windows
        state.apps[Self.pid] = TrackedApp(
            state: ApplicationState(pid: Self.pid, bundleIdentifier: "com.tinyspeck.slackmacgap", localizedName: "Slack", isHidden: false),
            isActive: true)
        state.visibleSpaces = [1]
        return state
    }

    private func read(isVisible: Bool, alpha: Float) -> ReducerInput {
        .windowServerStateRead([WsWindowSnapshot(wid: Self.wid, position: CGPoint(x: 10, y: 10), size: CGSize(width: 800, height: 600),
                                                 isFullscreen: false, isVisible: isVisible, alpha: alpha)])
    }

    @Test func aReadThatFindsTheWindowOnScreenDropsThePlaceholder() {
        var state = state([trackedWindow(Self.wid, Self.pid, order: 0, cgsPhantomLatch: true)])
        let effects = WindowEventReducer.reduce(&state, read(isVisible: true, alpha: 1))
        #expect(effects.contains(Self.remove) && !effects.contains(Self.add))
    }

    @Test func aReadThatFindsTheLastWindowTransparentAsksForThePlaceholder() {
        let window = trackedWindow(Self.wid, Self.pid, order: 0, isOrderedIn: true)
        var alone = state([window]), beside = state([window, trackedWindow(8, Self.pid, order: 1, isOrderedIn: true)])
        let effects = WindowEventReducer.reduce(&alone, read(isVisible: true, alpha: 0))
        #expect(effects.contains(Self.add) && !effects.contains(Self.remove))
        #expect(!WindowEventReducer.reduce(&beside, read(isVisible: true, alpha: 0)).contains(Self.add))
    }

    /// The latch was beaten by the window being on screen. Off screen again, it counts.
    @Test func anOrderOutOfALatchedLastWindowAsksForThePlaceholder() {
        var state = state([trackedWindow(Self.wid, Self.pid, order: 0, cgsPhantomLatch: true, isOrderedIn: true)])
        let effects = WindowEventReducer.reduce(&state, .windowOrderedOut(wid: Self.wid, inSpaceTransition: false))
        #expect(effects.contains(Self.add))
    }

    /// A window on no Space and not on screen is a phantom until something names its Space.
    @Test func aWindowThatIsGivenASpaceDropsThePlaceholder() {
        func landed(newlyTracked: Bool) -> ReducerInput {
            .discoveryLanded(wid: Self.wid, accepted: true, newlyTracked: newlyTracked, adoptedAsInactiveTab: false,
                             spaceMembership: .known([1]), isOrderedIn: false, tabGroup: .unknown)
        }
        for input in [.spaceMembershipChanged(wid: Self.wid, spaceId: 1, added: true, now: 1, inSpaceTransition: false),
                      .spacesSynced(windowToSpaces: [Self.wid: [1]], queried: [Self.wid], answered: [Self.wid],
                                    placedByWindowServer: [], topologyChanged: false),
                      landed(newlyTracked: true), landed(newlyTracked: false)] as [ReducerInput] {
            var state = state([trackedWindow(Self.wid, Self.pid, order: 0, spaceIds: [])])
            #expect(state.isPhantom(state.windows[0]))
            #expect(WindowEventReducer.reduce(&state, input).contains(Self.remove), "\(input)")
        }
    }
}
