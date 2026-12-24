import XCTest
@testable import WindowTracking

final class ThrottleSlotTests: XCTestCase {
    func testAfterTheWindowTheNextCallRunsNow() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 1200, delayNs: 200, tailScheduled: false), .runNow) // elapsed == delay
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 5000, delayNs: 200, tailScheduled: true), .runNow)  // well past, even with a stale tail flag
    }

    func testAClockGoingBackwardsRunsNow() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 500, delayNs: 200, tailScheduled: false), .runNow)
    }

    /// A page load retitles a Chrome window several times within 200ms, and the switcher must end on
    /// the last title, not the second one
    func testTheTailRunsTheLatestWorkOfABurst() {
        var slot = ThrottleSlot<String>()
        XCTAssertEqual(slot.offer("A", nowNs: 0, delayNs: 200), .runNow)
        XCTAssertEqual(slot.offer("B", nowNs: 30, delayNs: 200), .scheduleTail(remainingNs: 170))
        let tail = slot.tailGeneration
        XCTAssertEqual(slot.offer("C", nowNs: 60, delayNs: 200), .coalesce)
        XCTAssertEqual(slot.offer("D", nowNs: 90, delayNs: 200), .coalesce)
        XCTAssertEqual(slot.takeTail(nowNs: 200, generation: tail), "D")
    }

    func testTheTailRestartsTheWindow() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        XCTAssertEqual(slot.takeTail(nowNs: 200, generation: slot.tailGeneration), "B")
        XCTAssertFalse(slot.tailScheduled)
        XCTAssertEqual(slot.offer("C", nowNs: 250, delayNs: 200), .scheduleTail(remainingNs: 150))
    }

    /// the tail's deadline passed but its queue was busy, and a newer call ran on the leading edge first
    func testALateTailCannotLandOlderWorkOverNewer() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        let lateTail = slot.tailGeneration
        XCTAssertEqual(slot.offer("C", nowNs: 500, delayNs: 200), .runNow)
        XCTAssertNil(slot.takeTail(nowNs: 510, generation: lateTail))
    }

    /// The same after a newer leading edge, with newer work already waiting for a tail of its own: running the
    /// retired tail then would run that work early, inside the window that edge started.
    func testATailRetiredByALeadingEdgeDoesNotRunTheNextWindowsWorkEarly() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        let retired = slot.tailGeneration
        XCTAssertEqual(slot.offer("C", nowNs: 500, delayNs: 200), .runNow)
        XCTAssertEqual(slot.offer("D", nowNs: 530, delayNs: 200), .scheduleTail(remainingNs: 170))
        XCTAssertNil(slot.takeTail(nowNs: 540, generation: retired))
        XCTAssertEqual(slot.takeTail(nowNs: 700, generation: slot.tailGeneration), "D")
    }

    /// The next offer after a reset is a leading edge, however recently the last one ran.
    func testAResetStartsANewWindowAndRetiresTheOldTail() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        let retired = slot.tailGeneration
        slot.reset()
        XCTAssertEqual(slot.offer("C", nowNs: 60, delayNs: 200), .runNow)
        XCTAssertEqual(slot.offer("D", nowNs: 90, delayNs: 200), .scheduleTail(remainingNs: 170))
        let current = slot.tailGeneration
        XCTAssertNil(slot.takeTail(nowNs: 200, generation: retired))
        XCTAssertEqual(slot.takeTail(nowNs: 260, generation: current), "D")
    }
}
