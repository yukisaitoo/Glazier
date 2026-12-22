import CoreGraphics
@testable import Switcher
import Testing

@Suite struct PointerPolicyTests {
    private let map = PointerMap(
        isOpen: true, panel: CGRect(x: 100, y: 200, width: 340, height: 140),
        viewport: CGRect(x: 120, y: 220, width: 300, height: 100), scrollOffset: 0,
        tiles: [
            .init(windowID: 1, frame: CGRect(x: 0, y: 0, width: 140, height: 100)),
            .init(
                windowID: 2, frame: CGRect(x: 150, y: 0, width: 140, height: 100),
                buttons: [
                    .init(command: .close, frame: CGRect(x: 160, y: 50, width: 14, height: 14)),
                    .init(command: .toggleMinimized, frame: CGRect(x: 181, y: 50, width: 14, height: 14))
                ])
        ])
    private let onClose = CGPoint(x: 285, y: 275)
    private let onMinimize = CGPoint(x: 306, y: 275)
    private let onFirst = CGPoint(x: 130, y: 230)
    private let onSecond = CGPoint(x: 400, y: 230)
    private let onPadding = CGPoint(x: 105, y: 205)
    private let outside = CGPoint(x: 50, y: 50)

    private typealias Verdict = PointerPolicy.Verdict

    /// The policy behind a reference, so that a call that changes it can stand inside `#expect`.
    private final class Pointer {
        private var policy = PointerPolicy()

        func handle(_ event: PointerPolicy.Event, at point: CGPoint, map: PointerMap) -> Verdict {
            policy.handle(event, at: point, map: map)
        }
    }

    @Test func aClickOnATilePicksItsWindow() {
        let policy = Pointer()
        #expect(policy.handle(.down(.left), at: onFirst, map: map) == .swallow)
        #expect(policy.handle(.upped(.left), at: onFirst, map: map) == Verdict(swallows: true, effect: .pick(1)))
    }

    @Test func aPressThatEndsOnAnotherTilePicksNothing() {
        let policy = Pointer()
        _ = policy.handle(.down(.left), at: onFirst, map: map)
        #expect(policy.handle(.upped(.left), at: onSecond, map: map) == .swallow)
    }

    @Test func aClickOutsideClosesThePanelAndNeverReachesTheAppBehind() {
        let policy = Pointer()
        #expect(policy.handle(.down(.left), at: outside, map: map) == .swallow)
        #expect(policy.handle(.upped(.left), at: outside, map: map) == Verdict(swallows: true, effect: .close))
    }

    @Test func aPressOnThePanelThatEndsOutsideDoesNotClose() {
        let policy = Pointer()
        for start in [onFirst, onPadding] {
            _ = policy.handle(.down(.left), at: start, map: map)
            #expect(policy.handle(.upped(.left), at: outside, map: map) == .swallow)
        }
    }

    @Test func aClickOnAWindowButtonRunsItsCommandAndPicksNothing() {
        let policy = Pointer()
        #expect(policy.handle(.down(.left), at: onClose, map: map) == .swallow)
        #expect(policy.handle(.upped(.left), at: onClose, map: map) == Verdict(swallows: true, effect: .command(.close, 2)))
    }

    @Test func aPressOnOneButtonThatEndsOnAnotherOrOnTheTileDoesNothing() {
        let policy = Pointer()
        _ = policy.handle(.down(.left), at: onClose, map: map)
        #expect(policy.handle(.upped(.left), at: onMinimize, map: map) == .swallow)
        _ = policy.handle(.down(.left), at: onClose, map: map)
        #expect(policy.handle(.upped(.left), at: onSecond, map: map) == .swallow)
        _ = policy.handle(.down(.left), at: onSecond, map: map)
        #expect(policy.handle(.upped(.left), at: onClose, map: map) == .swallow)
    }

    @Test func aClickOnThePaddingDoesNothing() {
        let policy = Pointer()
        #expect(policy.handle(.down(.left), at: onPadding, map: map) == .swallow)
        #expect(policy.handle(.upped(.left), at: onPadding, map: map) == .swallow)
    }

    @Test func theEndOfADragBegunBeforeThePanelShowedPasses() {
        let policy = Pointer()
        #expect(policy.handle(.upped(.left), at: onFirst, map: map) == .pass)
        #expect(policy.handle(.upped(.left), at: outside, map: map) == .pass)
    }

    @Test func withNoPanelEveryButtonPasses() {
        let policy = Pointer()
        for button in [PointerPolicy.Button.left, .right, .other] {
            #expect(policy.handle(.down(button), at: onFirst, map: PointerMap()) == .pass)
            #expect(policy.handle(.upped(button), at: onFirst, map: PointerMap()) == .pass)
        }
    }

    @Test func aButtonSwallowedGoingDownIsSwallowedComingUpThoughThePanelHasGone() {
        let policy = Pointer()
        _ = policy.handle(.down(.left), at: onFirst, map: map)
        #expect(policy.handle(.upped(.left), at: onFirst, map: PointerMap()) == .swallow)
        #expect(policy.handle(.upped(.left), at: onFirst, map: PointerMap()) == .pass)
    }

    @Test func aRightClickPassesOnThePanelAndIsSwallowedOutside() {
        let policy = Pointer()
        #expect(policy.handle(.down(.right), at: onFirst, map: map) == .pass)
        #expect(policy.handle(.upped(.right), at: onFirst, map: map) == .pass)
        #expect(policy.handle(.down(.right), at: outside, map: map) == .swallow)
        #expect(policy.handle(.upped(.right), at: outside, map: map) == .swallow)
    }

    @Test func theMiddleButtonIsSwallowedEverywhereAndDoesNothing() {
        let policy = Pointer()
        for point in [onFirst, outside] {
            #expect(policy.handle(.down(.other), at: point, map: map) == .swallow)
            #expect(policy.handle(.upped(.other), at: point, map: map) == .swallow)
        }
    }

    @Test func aPressSeenAgainForgetsTheOneBefore() {
        let policy = Pointer()
        _ = policy.handle(.down(.left), at: onFirst, map: map)
        _ = policy.handle(.down(.left), at: onSecond, map: map)
        #expect(policy.handle(.upped(.left), at: onSecond, map: map) == Verdict(swallows: true, effect: .pick(2)))
    }

    @Test func onlyButtonEventsAreButtonEvents() {
        #expect(PointerPolicy.Event(.leftMouseDown) == .down(.left))
        #expect(PointerPolicy.Event(.rightMouseUp) == .upped(.right))
        #expect(PointerPolicy.Event(.otherMouseDown) == .down(.other))
        #expect(PointerPolicy.Event(.mouseMoved) == nil)
        #expect(PointerPolicy.Event(.tapDisabledByTimeout) == nil)
    }

    @Test func theWatchForgetsHeldButtonsWhenThePanelCloses() {
        let watch = PointerWatch()
        watch.publish(map)
        #expect(watch.decide(.down(.left), at: outside) == .swallow)
        watch.publish(PointerMap())
        watch.publish(map)
        // Another app's drag ends over the panel at its next showing.
        #expect(watch.decide(.upped(.left), at: outside) == .pass)
    }
}
