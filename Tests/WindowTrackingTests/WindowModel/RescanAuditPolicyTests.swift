import CoreGraphics
import Foundation
import Testing
@testable import WindowTracking

@Suite struct RescanAuditPolicyTests {
    private typealias Policy = RescanAuditPolicy
    private let frame = CGRect(x: 10, y: 20, width: 300, height: 200)

    private func rows(_ wid: CGWindowID, _ bounds: CGRect, isVisible: Bool = true, tags: UInt64 = 0) -> [CGWindowID: WsRawWindow] {
        var row = WsRawWindow(
            wid: wid, pid: 7, attributes: isVisible ? WsWindowState.visibleAttribute : 0, level: 0, spaceTypeMask: 0, title: "")
        (row.bounds, row.tags) = (bounds, tags)
        return [wid: row]
    }

    private func held(_ change: (inout Policy.Held) -> Void = { _ in }) -> [Policy.Held] {
        var window = Policy.Held(wid: 1, frame: frame, isOnScreen: true)
        change(&window)
        return [window]
    }

    /// The app of window 2 was too slow to describe it the first time, so the next rescan asks again.
    @Test func aWindowAnEarlierRescanAskedForWasNotMissed() {
        let first = Policy.firstAsked([2], asked: [], listed: [1, 2])
        #expect(first.new == [2])
        let second = Policy.firstAsked([2, 3], asked: first.asked, listed: [1, 2, 3])
        #expect(second.new == [3])
        // Asked for no longer, since it has been given up on, and then again once its app has another window.
        let pause = Policy.firstAsked([], asked: second.asked, listed: [1, 2, 3])
        #expect(Policy.firstAsked([2], asked: pause.asked, listed: [1, 2, 3]).new.isEmpty)
        #expect(Policy.firstAsked([], asked: pause.asked, listed: [1]).asked.isEmpty)
    }

    @Test func aModelThatAgreesHasNoFault() {
        #expect(Policy.differences(held(), rows: rows(1, frame)).isEmpty)
        #expect(Policy.differences(held(), rows: rows(1, frame.offsetBy(dx: 0.6, dy: 0))).isEmpty)
    }

    @Test func aWindowElsewhereThanTheModelHasItIsAFault() {
        let actual = frame.offsetBy(dx: 40, dy: 0)
        #expect(Policy.differences(held(), rows: rows(1, actual)) == [.frame(1, held: frame, actual: actual)])
    }

    /// Two looks at a window under the pointer both differ, and never with the same values.
    @Test func aWindowBeingMovedGivesAnotherFaultAtEachLook() {
        let first = Policy.differences(held(), rows: rows(1, frame.offsetBy(dx: 40, dy: 0)))
        let second = Policy.differences(held(), rows: rows(1, frame.offsetBy(dx: 80, dy: 0)))
        #expect(Set(first).isDisjoint(with: second))
    }

    @Test func aWindowTheServerDoesNotKnowIsGone() {
        #expect(Policy.differences(held(), rows: [:]) == [.gone(1)])
    }

    @Test func aWindowOffScreenIsNotJudgedByItsFrame() {
        let away = rows(1, .zero, isVisible: false)
        #expect(Policy.differences(held { $0.isOnScreen = false }, rows: away).isEmpty)
        #expect(Policy.differences(held(), rows: away) == [.onScreen(1, held: true)])
    }

    @Test func backgroundTabsAndMinimisedWindowsAreLeftOut() {
        #expect(Policy.differences(held { $0.isBackgroundTab = true }, rows: [:]).isEmpty)
        #expect(Policy.differences(held { $0.isMinimized = true }, rows: rows(1, .zero)).isEmpty)
        #expect(Policy.differences(held(), rows: rows(1, .zero, tags: WsWindowState.minimizedTag)).isEmpty)
    }

    @Test func aSpaceCountsOnlyWhenTheModelHeldTheSameSinceItWasAsked() {
        let answered: [CGWindowID: [UInt64]] = [1: [5], 2: [5], 3: [], 4: [6, 5]]
        let asked: [CGWindowID: [UInt64]] = [1: [4], 2: [4], 3: [4], 4: [5, 6]]
        var now = asked
        now[2] = [7]
        #expect(Policy.spaceDifferences(asked: asked, held: now, answered: answered) == [.space(1, held: [4], actual: [5])])
    }
}
