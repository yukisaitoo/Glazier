import XCTest
@testable import WindowTracking

final class CoalescedWorkTests: XCTestCase {
    private final class Queue {
        var jobs = [() -> Void]()

        func enqueue(_ work: @escaping () -> Void) {
            jobs.append(work)
        }

        func runNext() {
            jobs.removeFirst()()
        }
    }

    func testSlowReadRetainsOneFollowUpAndAppliesEveryCompletedBatch() {
        let queue = Queue()
        var batches = [Set<Int>]()
        var completions = [() -> Void]()
        var applied = 0
        let coalescer = BatchCoalescer<Int>(enqueue: queue.enqueue) { batch, finish in
            batches.append(batch)
            completions.append {
                applied += 1
                finish()
            }
        }
        coalescer.request([1])
        coalescer.request([2])
        XCTAssertEqual(queue.jobs.count, 1)
        queue.runNext()
        XCTAssertEqual(batches, [[1, 2]])
        for _ in 0..<1000 { coalescer.request([1, 3]) }
        XCTAssertTrue(coalescer.accepts(1), "Geometry input must not starve the active read")
        XCTAssertTrue(queue.jobs.isEmpty)
        XCTAssertEqual(batches.count, 1)
        completions.removeFirst()()
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(queue.jobs.count, 1)
        queue.runNext()
        XCTAssertEqual(batches, [[1, 2], [1, 3]])
        for _ in 0..<1000 { coalescer.request([1]) }
        completions.removeFirst()()
        XCTAssertEqual(applied, 2)
        queue.runNext()
        XCTAssertEqual(batches.last, [1])
        completions.removeFirst()()
        XCTAssertEqual(applied, 3)
        XCTAssertTrue(queue.jobs.isEmpty)
    }

    func testSemanticEventInvalidatesOnlyItsWindowUntilTheFollowUpStarts() {
        let queue = Queue()
        var finishes = [() -> Void]()
        let coalescer = BatchCoalescer<CGWindowID>(enqueue: queue.enqueue) { _, finish in
            finishes.append(finish)
        }
        coalescer.request([1, 2])
        queue.runNext()
        coalescer.invalidate(ReducerInput.windowOrderedOut(wid: 1, inSpaceTransition: false).invalidatedWindowStateReads)
        coalescer.request([1])
        XCTAssertFalse(coalescer.accepts(1))
        XCTAssertTrue(coalescer.accepts(2))
        finishes.removeFirst()()
        XCTAssertFalse(coalescer.accepts(2), "Finished batches must not retain window identities")
        queue.runNext()
        XCTAssertTrue(coalescer.accepts(1))
        finishes.removeFirst()()
    }

    func testOldQueryCannotUndoANewerOrderInOrOrderOut() {
        for initiallyVisible in [false, true] {
            let queue = Queue()
            var state = visibilityState(initiallyVisible)
            var complete: (() -> Void)?
            var coalescer: BatchCoalescer<CGWindowID>!
            coalescer = BatchCoalescer(enqueue: queue.enqueue) { _, finish in
                let snapshot = WsWindowSnapshot(wid: 1, position: .zero, size: CGSize(width: 800, height: 600),
                    isFullscreen: false, isVisible: initiallyVisible)
                complete = {
                    if coalescer.accepts(snapshot.wid) {
                        _ = WindowEventReducer.reduce(&state, .windowServerStateRead([snapshot]))
                    }
                    finish()
                }
            }
            coalescer.request([1])
            queue.runNext()
            let event: ReducerInput = initiallyVisible ? .windowOrderedOut(wid: 1, inSpaceTransition: false)
                : .windowOrderedIn(wid: 1, now: 1, inSpaceTransition: false)
            coalescer.invalidate(event.invalidatedWindowStateReads)
            let effects = WindowEventReducer.reduce(&state, event)
            for effect in effects {
                if case .queryWindowServerState(let wids) = effect { coalescer.request(Set(wids)) }
            }
            XCTAssertEqual(state.window(1)?.isOrderedIn, !initiallyVisible)
            complete?()
            XCTAssertEqual(state.window(1)?.isOrderedIn, !initiallyVisible,
                "An old snapshot cannot undo the semantic edge while its follow-up is queued")
            XCTAssertEqual(queue.jobs.count, 1)
        }
    }

    func testLifecycleSpaceAndAttentionFenceReadsButGeometryDoesNot() {
        XCTAssertEqual(ReducerInput.windowDestroyed(wid: 1).invalidatedWindowStateReads, [1])
        XCTAssertEqual(ReducerInput.livenessConfirmedDead(wid: 1).invalidatedWindowStateReads, [1])
        XCTAssertEqual(ReducerInput.discoveryLanded(wid: 1, accepted: true, newlyTracked: true,
            adoptedAsInactiveTab: false, spaceMembership: .known([2]), isOrderedIn: true,
            tabGroup: .unknown).invalidatedWindowStateReads, [1])
        XCTAssertEqual(ReducerInput.spaceMembershipChanged(wid: 1, spaceId: 2, added: true,
            now: 1, inSpaceTransition: true).invalidatedWindowStateReads, [1])
        XCTAssertEqual(ReducerInput.attentionCommitted(wid: 1, observed: 2, at: 1).invalidatedWindowStateReads, [1, 2])
        XCTAssertTrue(ReducerInput.windowMovedOrResized(wid: 1, inSpaceTransition: false).invalidatedWindowStateReads.isEmpty)
    }

    /// Nothing else re-reads a frame after a move, so a read dropped by a focus or a Space event is asked for again.
    func testAReadDroppedByAFocusIsOwedAgainAndOnlyThatOne() {
        let queue = Queue()
        let coalescer = BatchCoalescer<CGWindowID>(enqueue: queue.enqueue) { _, _ in }
        coalescer.request([1, 3])
        XCTAssertEqual(coalescer.invalidate([1]), [], "a read that has not started yet is newer than the event")
        queue.runNext()
        XCTAssertEqual(coalescer.invalidate([1, 2]), [1])
        XCTAssertEqual(coalescer.invalidate([1]), [])
        XCTAssertTrue(ReducerInput.attentionCommitted(wid: 1, observed: 1, at: 1).leavesItsWindowsUnread)
        XCTAssertTrue(ReducerInput.spaceMembershipChanged(wid: 1, spaceId: 2, added: true, now: 1,
                                                          inSpaceTransition: false).leavesItsWindowsUnread)
        XCTAssertFalse(ReducerInput.windowDestroyed(wid: 1).leavesItsWindowsUnread)
    }

    func testEmptyRequestSchedulesNothing() {
        let queue = Queue()
        let coalescer = BatchCoalescer<Int>(enqueue: queue.enqueue) { _, _ in }
        coalescer.request([])
        XCTAssertTrue(queue.jobs.isEmpty)
    }

    func testRequestsDuringApplyAreRetainedInTheNextRead() {
        let queue = Queue()
        var coalescer: BatchCoalescer<Int>!
        var batches = [Set<Int>]()
        coalescer = BatchCoalescer(enqueue: queue.enqueue) { batch, finish in
            batches.append(batch)
            if batches.count == 1 { coalescer.request([2]) }
            finish()
        }
        coalescer.request([1])
        queue.runNext()
        queue.runNext()
        XCTAssertEqual(batches, [[1], [2]])
        XCTAssertTrue(queue.jobs.isEmpty)
    }

    private func visibilityState(_ visible: Bool) -> TrackedWindowState {
        var state = TrackedWindowState()
        var window = TrackedWindow(id: "wid-1", wid: 1, pid: 42, title: "A",
            size: CGSize(width: 800, height: 600), position: .zero,
            spaceIds: [1], spaceIsBorrowed: false,
            isFullscreen: false, isFullscreenMirrored: false, isMinimized: false,
            isWindowlessApp: false, cgsPhantomLatch: false, lastFocusOrder: 0,
            creationOrder: 0, hasThumbnail: true)
        window.isOrderedIn = visible
        state.windows = [window]
        state.apps[42] = TrackedApp(state: ApplicationState(pid: 42, bundleIdentifier: "test.app",
            localizedName: "Test", isHidden: false), isActive: true)
        state.visibleSpaces = [1]
        state.frontmostPid = 42
        return state
    }
}
