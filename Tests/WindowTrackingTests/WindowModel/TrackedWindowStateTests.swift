import CoreGraphics
import Testing
@testable import WindowTracking

private let app: pid_t = 100
private let otherApp: pid_t = 200

struct TrackedWindowStateTests {
    @Test func dropsWhatIsRememberedForAWindowThatLeft() {
        var carried = TrackedWindowState.Carried()
        carried.recentlyCreated = [1]
        carried.pendingSpaceRemoval = [1: 3]
        carried.pendingFocusPromotion = [1: .asserted(at: 1)]
        carried.transparentRereads = [1: 2]
        carried.offScreen = [1]
        carried.orderedInUntracked = [1]
        carried.dropRemovedWindow(1)
        var expected = TrackedWindowState.Carried()
        expected.offScreen = [1]
        expected.orderedInUntracked = [1]
        #expect(carried == expected)
    }

    // MARK: - a surface replaced under the same AX element

    /// The retired surface is wid 1, last focused at 10. Its replacement is wid 9, at the back of the order.
    private static func afterReplacement(others: [TrackedWindow]) -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = others + [trackedWindow(9, app, order: others.count, creationOrder: 50)]
        return state
    }

    private static func retired() -> TrackedWindowState.RetiredSurface {
        .init(wid: 1, focusedAt: 10, focusRank: 0, creationOrder: 4)
    }

    private static func window(_ wid: CGWindowID, _ pid: pid_t = app, order: Int, focusedAt: Double) -> TrackedWindow {
        var window = trackedWindow(wid, pid, order: order)
        window.focusedAt = focusedAt
        return window
    }

    @Test func theReplacementTakesTheRetiredWindowsPlaceAndFocus() {
        var state = Self.afterReplacement(others: [Self.window(2, otherApp, order: 0, focusedAt: 10)])
        let restoresFocus = state.inheritRetiredSurface(9, from: Self.retired(), mayRestoreFocus: true)
        #expect(restoresFocus)
        #expect(state.window(9)?.focusedAt == 10)
        #expect(state.window(9)?.creationOrder == 4)
        #expect(state.window(9)?.lastFocusOrder == 0, "it wins the tie with a window focused at the same time")
    }

    @Test func aNewerFocusInAnotherAppKeepsTheReplacementFromTheFront() {
        var state = Self.afterReplacement(others: [Self.window(2, otherApp, order: 0, focusedAt: 11),
                                                   Self.window(3, order: 1, focusedAt: 5)])
        let restoresFocus = state.inheritRetiredSurface(9, from: Self.retired(), mayRestoreFocus: true)
        #expect(!restoresFocus)
        #expect(state.window(2)?.lastFocusOrder == 0)
        #expect(state.window(9)?.lastFocusOrder == 1, "still ahead of what was focused before it")
    }

    @Test func aWindowThatWasNotFocusedRestoresNoFocus() {
        var state = Self.afterReplacement(others: [Self.window(2, order: 0, focusedAt: 10)])
        let restoresFocus = state.inheritRetiredSurface(9, from: Self.retired(), mayRestoreFocus: false)
        #expect(!restoresFocus)
        #expect(state.window(9)?.lastFocusOrder == 1)
    }

    /// Before the first focus the order lives in the rank alone.
    @Test func aReplacedWindowThatWasNeverFocusedKeepsItsPlaceInTheOrder() {
        var state = Self.afterReplacement(others: [
            Self.window(2, otherApp, order: 0, focusedAt: 0), Self.window(3, otherApp, order: 1, focusedAt: 0)
        ])
        let retired = TrackedWindowState.RetiredSurface(wid: 1, focusedAt: 0, focusRank: 1, creationOrder: 4)
        _ = state.inheritRetiredSurface(9, from: retired, mayRestoreFocus: false)
        #expect(state.windows.sorted { $0.lastFocusOrder < $1.lastFocusOrder }.map(\.wid) == [2, 9, 3])
    }

    /// A new window is assumed to be on the current Space until something answers.
    @Test func aSpaceEventReplacesAnAssumedSpaceAndAddsToAKnownOne() {
        var state = TrackedWindowState()
        state.windows = [trackedWindow(1, 7, order: 0, spaceIds: [1]), trackedWindow(2, 7, order: 1, spaceIds: [1])]
        state.windows[1].spaceMembershipObservation = .known([1])
        for wid: CGWindowID in [1, 2] { _ = state.applySpaceMembershipDelta(wid, spaceId: 5, added: true) }
        #expect(state.window(1)?.spaceIds == [5])
        #expect(state.window(2)?.spaceIds == [1, 5])
    }
}
