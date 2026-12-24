import CoreGraphics
import XCTest
@testable import WindowTracking

/// The place in the focus order an app's windowless entry takes over from the app's windows
/// (`TrackedWindowState.inheritWindowlessFocus`).
final class TrackedWindowStateFocusTests: XCTestCase {
    private static let pid: pid_t = 15690
    private static let otherPid: pid_t = 681
    private static let closedWid: CGWindowID = 4274
    private static let olderWid: CGWindowID = 4557
    private static let otherWid: CGWindowID = 664

    private func state(_ windows: [TrackedWindow]) -> TrackedWindowState {
        var s = TrackedWindowState()
        s.windows = windows
        s.visibleSpaces = [1]
        return s
    }

    private func order(_ state: TrackedWindowState, _ wid: CGWindowID) -> Int? {
        state.window(wid)?.lastFocusOrder
    }

    private func placeholder(order: Int) -> TrackedWindow {
        TrackedWindow(id: "pid-\(Self.pid)", wid: nil, pid: Self.pid, isWindowlessApp: true, lastFocusOrder: order)
    }

    func testLastWindowTransfersItsFocusHistoryToTheAppEntry() {
        var closed = trackedWindow(Self.closedWid, Self.pid, "Closed", order: 0)
        closed.focusedAt = 20
        var other = trackedWindow(Self.otherWid, Self.otherPid, "Other", order: 0)
        other.focusedAt = 10
        let entry = placeholder(order: 1)
        var s = state([other, entry])
        s.inheritWindowlessFocus(entry.id, replacing: [closed])
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.lastFocusOrder, 0)
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.focusedAt, 20)
        XCTAssertEqual(order(s, Self.otherWid), 1)
        _ = s.noteFocus(Self.otherWid, at: 30)
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.lastFocusOrder, 1)
    }

    func testDelayedCloseCannotPromoteTheAppAheadOfANewerFocus() {
        var closed = trackedWindow(Self.closedWid, Self.pid, "Closed", order: 1)
        closed.focusedAt = 10
        var other = trackedWindow(Self.otherWid, Self.otherPid, "Other", order: 0)
        other.focusedAt = 20
        let entry = placeholder(order: 1)
        var s = state([other, entry])
        s.now = 30
        s.inheritWindowlessFocus(entry.id, replacing: [closed])
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.focusedAt, 10)
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.lastFocusOrder, 1)
        XCTAssertEqual(order(s, Self.otherWid), 0)
    }

    func testWindowlessEntryKeepsSeededRankThroughBatchRemoval() {
        let earlier = trackedWindow(900, 99, "Removed earlier", order: 0)
        let closed = trackedWindow(Self.closedWid, Self.pid, "Closed", order: 2)
        let first = trackedWindow(Self.otherWid, Self.otherPid, "First survivor", order: 0)
        let last = trackedWindow(901, Self.otherPid, "Last survivor", order: 1)
        let entry = placeholder(order: 2)
        var s = state([first, last, entry])
        s.inheritWindowlessFocus(entry.id, replacing: [earlier, closed])
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.focusedAt, 0)
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.lastFocusOrder, 1)
        XCTAssertEqual(order(s, Self.otherWid), 0)
        XCTAssertEqual(order(s, 901), 2)
    }

    func testClosingSeveralWindowsKeepsTheAppsMostRecentPosition() {
        var recent = trackedWindow(Self.closedWid, Self.pid, "Recent", order: 0)
        recent.focusedAt = 20
        var older = trackedWindow(Self.olderWid, Self.pid, "Older", order: 2)
        older.focusedAt = 5
        var other = trackedWindow(Self.otherWid, Self.otherPid, "Other", order: 0)
        other.focusedAt = 10
        let entry = placeholder(order: 1)
        for removed in [[older, recent], [recent, older]] {
            var s = state([other, entry])
            s.inheritWindowlessFocus(entry.id, replacing: removed)
            XCTAssertEqual(s.windows.first { $0.id == entry.id }?.focusedAt, 20)
            XCTAssertEqual(s.windows.first { $0.id == entry.id }?.lastFocusOrder, 0)
        }
    }

    func testBulkClosePreservesTheRelativeOrderOfWindowlessApps() {
        let first = trackedWindow(Self.closedWid, Self.pid, "First", order: 0)
        let second = trackedWindow(900, 99, "Second", order: 1)
        let survivor = trackedWindow(Self.otherWid, Self.otherPid, "Survivor", order: 0)
        for pids in [[Self.pid, 99], [99, Self.pid]] {
            var s = state([survivor])
            for pid in pids {
                let entry = TrackedWindow(id: "pid-\(pid)", wid: nil, pid: pid,
                    isWindowlessApp: true, lastFocusOrder: s.windows.count)
                s.windows.append(entry)
                s.inheritWindowlessFocus(entry.id, replacing: [first, second])
            }
            XCTAssertEqual(s.windows.sorted { $0.lastFocusOrder < $1.lastFocusOrder }.map { $0.pid },
                [Self.pid, 99, Self.otherPid])
            XCTAssertEqual(Set(s.windows.map { $0.lastFocusOrder }), [0, 1, 2])
        }
    }

    /// The latch is the scenario, not a gate: `inheritWindowlessFocus` does not read it. The shell creates
    /// the placeholder because every remaining window is phantom, and the kernel inherits from that window.
    func testPhantomWindowTransfersItsFocusHistoryToTheAppEntry() {
        var phantom = trackedWindow(Self.closedWid, Self.pid, "Phantom", order: 0)
        phantom.focusedAt = 20
        phantom.cgsPhantomLatch = true
        var other = trackedWindow(Self.otherWid, Self.otherPid, "Other", order: 1)
        other.focusedAt = 10
        let entry = placeholder(order: 2)
        var s = state([phantom, other, entry])
        s.inheritWindowlessFocus(entry.id)
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.focusedAt, 20)
        XCTAssertEqual(s.windows.first { $0.id == entry.id }?.lastFocusOrder, 0)
        XCTAssertEqual(Set(s.windows.map { $0.lastFocusOrder }), [0, 1, 2])
    }

    func testNewWindowlessAppCannotInheritAnotherAppsFocus() {
        var other = trackedWindow(Self.otherWid, Self.otherPid, "Other", order: 0)
        other.focusedAt = 20
        let entry = placeholder(order: 1)
        var s = state([other, entry])
        s.inheritWindowlessFocus(entry.id, replacing: [other])
        XCTAssertEqual(s.windows.first { $0.id == entry.id }, entry)
        XCTAssertEqual(order(s, Self.otherWid), 0)
    }
}
