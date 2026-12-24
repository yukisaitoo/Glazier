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

    @Test func theLastInputsAreKeptInOrderAndNamed() {
        var recent = RecentInputs()
        for step in 0..<(RecentInputs.capacity + 3) {
            recent.append(.windowMovedOrResized(wid: CGWindowID(step), inSpaceTransition: false), at: Double(step))
        }
        recent.append(.windowFocused(wid: 202, now: 203), at: 203)
        #expect(recent.count == RecentInputs.capacity)
        let lines = recent.described(before: 204)
        #expect(lines.first == "-200.0s windowMovedOrResized #4")
        // Window 20 is not window 202.
        #expect(RecentInputs.lines(lines, about: 20, limit: 5) == ["-184.0s windowMovedOrResized #20"])
        #expect(RecentInputs.lines(lines, about: 202, limit: 5) == ["-2.0s windowMovedOrResized #202", "-1.0s windowFocused #202"])
        #expect(RecentInputs.lines(lines, about: 202, limit: 1) == ["-1.0s windowFocused #202"])
    }

    @Test func aWindowJustCreatedIsStillOnItsWay() {
        var recent = RecentInputs()
        recent.append(.windowCreated(wid: 9, now: 50, inSpaceTransition: false), at: 50)
        #expect(recent.wasCreated(9, since: 49) && !recent.wasCreated(9, since: 51) && !recent.wasCreated(8, since: 49))
    }

    /// The comparison runs on the main thread at each opening of the switcher.
    @Test func fiftyWindowsAmongFiveHundredTakeUnderAMillisecond() {
        let windows = (0..<50).map { Policy.Held(wid: CGWindowID($0), frame: frame, isOnScreen: true) }
        let all = (0..<500).map { rows(CGWindowID($0), frame).values.first! }
        let clock = ContinuousClock()
        let times = (0..<20).map { _ in
            clock.measure {
                let byWid = Dictionary(all.map { ($0.wid, $0) }) { first, _ in first }
                #expect(Policy.differences(windows, rows: byWid).isEmpty)
            }
        }
        #expect(times.sorted()[10] < .milliseconds(5), "an unoptimised build gets five times the room")
        print("audit of 50 windows: median \(times.sorted()[10])")
    }
}
