import XCTest
@testable import WindowTracking

final class AxCallBookTests: XCTestCase {
    func testAKeyRunsOneCallAndKeepsOnlyTheLatestRequestBehindIt() {
        var book = AxCallBook<String>()
        let first = book.request("k", "first", pid: 1)!
        XCTAssertNil(book.request("k", "second", pid: 1))
        XCTAssertNil(book.request("k", "third", pid: 1))
        XCTAssertNotNil(book.attemptBegins("k", first.generation, first.call))
        XCTAssertEqual(book.attemptEnded("k", first.generation)?.hasPending, true)
        let next = book.finish("k", first.generation)!
        XCTAssertEqual(next.call, "third")
        XCTAssertNotEqual(next.generation, first.generation)
        XCTAssertNil(book.attemptBegins("k", first.generation, first.call))
        XCTAssertNil(book.finish("k", next.generation))
        XCTAssertNotNil(book.request("k", "fourth", pid: 1), "a finished key must start the next request at once")
    }

    func testARequestOnAKeyInBackoffStartsAtOnceUnderANewGeneration() throws {
        var book = AxCallBook<String>()
        let old = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", old.generation, old.call))
        book.waitToRetry("k", old.generation)
        let fresh = try XCTUnwrap(book.request("k", "fresh", pid: 1),
                                  "the request waited behind the old call's delayed retry")
        XCTAssertEqual(fresh.call, "fresh")
        XCTAssertEqual(book.attemptEnded("k", fresh.generation)?.retryCount, 0)
        XCTAssertNil(book.attemptBegins("k", old.generation, old.call),
                     "the stale delayed retry ran alongside the new call")
    }

    func testARequestWhileARetryRunsQueuesBehindIt() {
        var book = AxCallBook<String>()
        let call = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", call.generation, call.call))
        book.waitToRetry("k", call.generation)
        XCTAssertNotNil(book.attemptBegins("k", call.generation, call.call))
        XCTAssertNil(book.request("k", "new", pid: 1), "two calls for one key ran at once")
        XCTAssertEqual(book.attemptEnded("k", call.generation)?.retryCount, 1)
        XCTAssertEqual(book.finish("k", call.generation)?.call, "new")
    }

    /// A call parked on its process's in-flight cap is dropped when the process exits, so nothing else would
    /// ever finish its key. The Dock reuses the same keys after a restart, and a reused pid reuses per-pid keys.
    func testAProcessExitReleasesItsKeysSoTheNextRequestRuns() {
        var book = AxCallBook<String>()
        let parked = book.request("sub-dock", "old dock", pid: 1)!
        let retrying = book.request("retrying", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("retrying", retrying.generation, retrying.call))
        book.waitToRetry("retrying", retrying.generation)
        let other = book.request("other", "other app", pid: 2)!
        XCTAssertTrue(book.processExited(1).isEmpty)
        XCTAssertEqual(book.request("sub-dock", "new dock", pid: 3)?.call, "new dock", "the key stayed busy forever")
        XCTAssertNil(book.attemptBegins("sub-dock", parked.generation, parked.call))
        XCTAssertNil(book.attemptEnded("retrying", retrying.generation),
                     "a dead process's call could still quarantine its pid")
        XCTAssertNotNil(book.attemptBegins("other", other.generation, other.call),
                        "another process's key was released")
    }

    /// A key asked on every summon must not run 1s timeouts back to back against a wedged app: the newest request
    /// replaces the old call at its retry, with the retry count and budget carried over.
    func testARequestForAQuarantinedAppWaitsOutTheBackoffAndReplacesTheCallAtTheRetry() {
        var book = AxCallBook<String>()
        let old = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", old.generation, old.call))
        book.waitToRetry("k", old.generation)
        XCTAssertNil(book.request("k", "newer", pid: 1, quarantined: true), "a wedged app's key skipped its backoff")
        XCTAssertNil(book.request("k", "newest", pid: 1, quarantined: true))
        XCTAssertEqual(book.attemptBegins("k", old.generation, old.call), "newest")
        XCTAssertEqual(book.attemptEnded("k", old.generation, quarantined: true)?.retryCount, 1)
        XCTAssertEqual(book.attemptEnded("k", old.generation, quarantined: true)?.hasPending, false)
        XCTAssertNil(book.request("k", "other pid", pid: 2, quarantined: true),
                     "a request arriving while the retry runs queues behind it")
    }

    func testAFailureWithARequestBehindItWaitsOnlyForTheSameQuarantinedApp() {
        var book = AxCallBook<String>()
        let call = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", call.generation, call.call))
        XCTAssertNil(book.request("k", "same app", pid: 1))
        XCTAssertEqual(book.attemptEnded("k", call.generation, quarantined: true)?.hasPending, false)
        XCTAssertEqual(book.attemptEnded("k", call.generation, quarantined: false)?.hasPending, true)
        XCTAssertNil(book.request("k", "other app", pid: 2))
        XCTAssertEqual(book.attemptEnded("k", call.generation, quarantined: true)?.hasPending, true)
        book.waitToRetry("k", call.generation)
        XCTAssertEqual(book.request("k", "other app again", pid: 2, quarantined: true)?.call, "other app again",
                       "another process's request waited on this one's backoff")
    }

    /// The Dock's keys and `badges` can hold a call for one Dock process with a request for another behind it.
    func testAProcessExitDropsItsPendingRequestOnAnotherProcessesKey() {
        var book = AxCallBook<String>()
        let current = book.request("badges", "new dock", pid: 3)!
        XCTAssertNil(book.request("badges", "old dock", pid: 1))
        XCTAssertTrue(book.processExited(1).isEmpty)
        XCTAssertNotNil(book.attemptBegins("badges", current.generation, current.call))
        XCTAssertEqual(book.attemptEnded("badges", current.generation)?.hasPending, false,
                       "a request for the dead process would run after the current call")
        XCTAssertNil(book.finish("badges", current.generation))
    }

    func testAProcessExitStartsAPendingRequestAddressedToAnotherProcess() {
        var book = AxCallBook<String>()
        let old = book.request("dock-hover", "old dock", pid: 1)!
        XCTAssertNil(book.request("dock-hover", "new dock", pid: 3))
        XCTAssertNotNil(book.request("same", "first", pid: 1))
        XCTAssertNil(book.request("same", "second", pid: 1))
        let restarts = book.processExited(1)
        XCTAssertEqual(restarts.map(\.call), ["new dock"])
        XCTAssertNil(book.attemptBegins("dock-hover", old.generation, old.call))
        XCTAssertTrue(book.processExited(3).isEmpty)
        XCTAssertEqual(book.request("dock-hover", "again", pid: 3)?.call, "again")
    }

    /// The window closed or the app went: its waiting requests go with it, and the next request for one of its keys
    /// starts at once. `wid-1-` is no prefix of another window's keys.
    func testRemovingByPrefixFreesThoseKeysAndDropsWhatTheyWereDoing() {
        var book = AxCallBook<String>()
        let running = book.request("wid-1-title", "old", pid: 1)!
        XCTAssertNil(book.request("wid-1-title", "waiting", pid: 1))
        let other = book.request("wid-12-title", "other window", pid: 1)!
        book.remove(withPrefix: "wid-1-")
        XCTAssertNil(book.attemptBegins("wid-1-title", running.generation, running.call))
        XCTAssertNil(book.finish("wid-1-title", running.generation), "a request for a window that is gone ran")
        XCTAssertEqual(book.request("wid-1-title", "new", pid: 1)?.call, "new")
        XCTAssertNotNil(book.attemptBegins("wid-12-title", other.generation, other.call))
    }
}
