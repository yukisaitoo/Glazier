import XCTest
@testable import WindowTracking

final class WindowSurfaceInventoryTests: XCTestCase {
    private func raw(_ wid: CGWindowID, pid: pid_t = 7, parent: CGWindowID = 0) -> WsRawWindow {
        WsRawWindow(wid: wid, pid: pid, attributes: 0, level: 0, spaceTypeMask: 0, title: "", parentWid: parent)
    }

    /// A snapshot issued and applied back to back, which is what every test that does not deliberately
    /// reorder the two wants.
    private func replace(_ rows: [WsRawWindow]) {
        WindowSurfaceInventory.replace(rows, issuedAt: WindowSurfaceInventory.beginSnapshot())
    }

    override func tearDown() {
        replace([])
    }

    func testLaunchDiscoveryWaitsForTheRestOfAPartiallyCompletedInventory() {
        replace([raw(1, pid: 10), raw(2, pid: 20), raw(3, pid: 20)])
        WindowSurfaceInventory.beginAcquisitions([1, 2, 3])
        WindowSurfaceInventory.finishAcquisition(1)
        XCTAssertTrue(WindowSurfaceInventory.isDiscoveryPending, "TextEdit arriving must not open the first frame before Finder")
        WindowSurfaceInventory.finishAcquisition(2)
        XCTAssertTrue(WindowSurfaceInventory.isDiscoveryPending, "A second window can still be awaiting its description")
        WindowSurfaceInventory.finishAcquisition(3)
        XCTAssertFalse(WindowSurfaceInventory.isDiscoveryPending, "A completed inventory must not delay a later first summon")
    }

    func testDisappearingWindowsAndExitingAppsReleasePendingDiscovery() {
        replace([raw(1, pid: 10), raw(2, pid: 20), raw(3, pid: 30)])
        WindowSurfaceInventory.beginAcquisitions([1, 2, 3])
        WindowSurfaceInventory.remove(1)
        WindowSurfaceInventory.remove(pid: 20)
        XCTAssertTrue(WindowSurfaceInventory.isDiscoveryPending)
        WindowSurfaceInventory.finishAcquisition(3)
        XCTAssertFalse(WindowSurfaceInventory.isDiscoveryPending, "a closed window and an exited app release their own entries")
        WindowSurfaceInventory.beginAcquisitions([3])
        replace([])
        XCTAssertFalse(WindowSurfaceInventory.isDiscoveryPending, "a window missing from a full snapshot releases its entry")
    }

    func testRepeatedAcquisitionRequestsDoNotKeepAResolvedWindowPending() {
        replace([raw(1)])
        WindowSurfaceInventory.beginAcquisitions([1])
        WindowSurfaceInventory.beginAcquisitions([1])
        WindowSurfaceInventory.finishAcquisition(1)
        XCTAssertFalse(WindowSurfaceInventory.isDiscoveryPending)
    }

    func testASnapshotDropsTheFencesItOutdates() {
        replace([raw(1, pid: 10), raw(2, pid: 20)])
        WindowSurfaceInventory.remove(1)
        WindowSurfaceInventory.remove(pid: 20)
        let stale = WindowSurfaceInventory.beginSnapshot()
        WindowSurfaceInventory.upsert([raw(3, pid: 30)], issuedAt: nil)
        WindowSurfaceInventory.replace([], issuedAt: stale)
        XCTAssertNotNil(WindowSurfaceInventory.raw(3), "a change made after the snapshot was issued still survives it")
        replace([])
        XCTAssertTrue(WindowSurfaceInventory.lastMutation.isEmpty)
        XCTAssertTrue(WindowSurfaceInventory.lastProcessRemoval.isEmpty)
    }

    func testASupersededBatchThatNeverRanDoesNotKeepDiscoveryPending() {
        replace([raw(1), raw(2)])
        WindowSurfaceInventory.beginAcquisitions([1, 2])
        WindowSurfaceInventory.beginAcquisitions([2])
        WindowSurfaceInventory.finishAcquisition(2)
        XCTAssertFalse(WindowSurfaceInventory.isDiscoveryPending)
    }

    func testChildAndSheetResolveToDocumentRoot() {
        replace([raw(1), raw(2, parent: 1), raw(3, parent: 2)])
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(3), 1)
    }

    func testNativeTabRowsRemainIndependentRoots() {
        replace([raw(1), raw(2)])
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(1), 1)
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(2), 2)
    }

    func testCrossProcessAndMissingParentsAreNotFollowed() {
        replace([raw(1, pid: 7, parent: 2), raw(2, pid: 8)])
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(1), 1)
        replace([raw(1, parent: 9)])
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(1), 1)
    }

    func testCycleStopsWithoutLooping() {
        replace([raw(1, parent: 2), raw(2, parent: 1)])
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(1), 2)
    }

    func testRemovingASurfaceDropsItsRelationship() {
        replace([raw(1), raw(2, parent: 1)])
        WindowSurfaceInventory.remove(2)
        XCTAssertEqual(WindowSurfaceInventory.representativeWid(2), 2)
    }

    func testLateFullSnapshotDoesNotEraseANewerTargetedUpsert() {
        let old = WindowSurfaceInventory.beginSnapshot()
        WindowSurfaceInventory.upsert([raw(2, parent: 1)], issuedAt: nil)
        WindowSurfaceInventory.replace([raw(2)], issuedAt: old)
        XCTAssertEqual(WindowSurfaceInventory.raw(2)?.parentWid, 1)
    }

    func testLateFullSnapshotDoesNotResurrectANewerRemoval() {
        replace([raw(1)])
        let old = WindowSurfaceInventory.beginSnapshot()
        WindowSurfaceInventory.remove(1)
        WindowSurfaceInventory.replace([raw(1)], issuedAt: old)
        XCTAssertNil(WindowSurfaceInventory.raw(1))
    }

    func testLateFullSnapshotDoesNotRestoreAnExitedProcessMissingFromTheInventory() {
        let old = WindowSurfaceInventory.beginSnapshot()
        WindowSurfaceInventory.remove(pid: 7)
        WindowSurfaceInventory.replace([raw(1)], issuedAt: old)
        XCTAssertNil(WindowSurfaceInventory.raw(1))
    }

    func testALateTargetedAnswerDoesNotBringBackAWindowClosedMeanwhile() {
        replace([raw(1), raw(2, pid: 8)])
        let query = WindowSurfaceInventory.beginQuery()
        defer { WindowSurfaceInventory.endQuery(query) }
        WindowSurfaceInventory.remove(1)
        WindowSurfaceInventory.remove(pid: 8)
        WindowSurfaceInventory.upsert([raw(1), raw(2, pid: 8), raw(3)], issuedAt: query)
        XCTAssertNil(WindowSurfaceInventory.raw(1))
        XCTAssertNil(WindowSurfaceInventory.raw(2))
        XCTAssertNotNil(WindowSurfaceInventory.raw(3))
    }

    /// The snapshot forgets its own fences, and the older query is still out.
    func testARemovalIsRememberedAcrossASnapshotWhileAQueryIsOut() {
        replace([raw(1)])
        let query = WindowSurfaceInventory.beginQuery(), later = WindowSurfaceInventory.beginQuery()
        WindowSurfaceInventory.remove(1)
        replace([])
        WindowSurfaceInventory.endQuery(later)
        WindowSurfaceInventory.upsert([raw(1)], issuedAt: query)
        XCTAssertNil(WindowSurfaceInventory.raw(1))
        WindowSurfaceInventory.endQuery(query)
    }

    func testAnAnswerToAQuestionAskedAfterTheRemovalCounts() {
        replace([raw(1)])
        let open = WindowSurfaceInventory.beginQuery()
        WindowSurfaceInventory.remove(1)
        let query = WindowSurfaceInventory.beginQuery()
        WindowSurfaceInventory.upsert([raw(1)], issuedAt: query)
        XCTAssertNotNil(WindowSurfaceInventory.raw(1))
        [open, query].forEach(WindowSurfaceInventory.endQuery)
    }

    /// Two targeted answers that land out of order are both of live windows.
    func testANewerUpsertDoesNotRefuseAnOlderQuery() {
        let query = WindowSurfaceInventory.beginQuery()
        WindowSurfaceInventory.upsert([raw(1)], issuedAt: nil)
        WindowSurfaceInventory.upsert([raw(1, parent: 5)], issuedAt: query)
        XCTAssertEqual(WindowSurfaceInventory.raw(1)?.parentWid, 5)
        WindowSurfaceInventory.endQuery(query)
    }

    func testTheRepresentativeIsLookedUpOnceEvenInACycle() {
        replace([raw(1, parent: 2), raw(2, parent: 1), raw(3), raw(4, parent: 3)])
        XCTAssertEqual(WindowSurfaceInventory.representative(of: raw(1, parent: 2))?.wid, 2)
        XCTAssertEqual(WindowSurfaceInventory.representative(of: raw(4, parent: 3))?.wid, 3)
        XCTAssertEqual(WindowSurfaceInventory.representative(of: raw(9))?.wid, 9)
    }

    func testOlderFullSnapshotCannotOverwriteANewerFullSnapshot() {
        let old = WindowSurfaceInventory.beginSnapshot()
        let new = WindowSurfaceInventory.beginSnapshot()
        WindowSurfaceInventory.replace([raw(2)], issuedAt: new)
        WindowSurfaceInventory.replace([raw(1)], issuedAt: old)
        XCTAssertNil(WindowSurfaceInventory.raw(1))
        XCTAssertNotNil(WindowSurfaceInventory.raw(2))
    }
}
