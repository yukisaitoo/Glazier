import Foundation

/// Runs outgoing AX calls on bounded pools, one at a time for each key and at most `maxInFlightPerPid` for each app. A
/// call that times out is retried with backoff and moves its app to the retry lane, so one beach-balling app can't
/// starve calls to the responsive ones. How the limits work together: docs/window-tracking/calls.md "One hung app
/// never holds up the others".
///
/// It does not delay calls against a guessed interval: a slow target admits fewer calls by itself, and a responsive
/// one is not made to wait.
class AxCallScheduler {
    static let shared = AxCallScheduler()

    // first-try: event-driven reads · scan: the bursty periodic inventory · retry: quarantine for timed-out
    // apps. Isolated from each other by width AND by QoS; see `init`.
    let axQueryFirstTryQueue: LabeledOperationQueue
    let axQueryScanQueue: LabeledOperationQueue
    let axQueryRetryQueue: LabeledOperationQueue

    /// How many calls to ONE process may be in flight at once, across all lanes: half the narrowest lane (6), so three
    /// workers always stay free for everyone else. Not lower: event-driven reads arrive per window, and serializing a
    /// healthy app's focus and title burst makes discovery visibly slow.
    private static let maxInFlightPerPid = 3

    private let lock = NSLock()
    private var book = AxCallBook<Call>()
    private var unresponsivePids = Set<pid_t>()
    private var slots = InFlightCap<pid_t, () -> Void>(limit: maxInFlightPerPid)

    private struct Call {
        let block: () throws -> Void
        let pid: pid_t?
        let context: String
        let scan: Bool
        let onGiveUp: (() -> Void)?
    }

    /// **The three lanes differ in QoS, not only in width.** An AX call is a synchronous Mach send, and macOS lends
    /// the caller's QoS to the receiving process meanwhile, so the QoS here also decides how fast the app answers.
    private init() {
        // Focus reads and element acquires: the only lane a user is ever waiting on, and the donation is
        // working FOR us here.
        axQueryFirstTryQueue = LabeledOperationQueue("axQueryFirstTry", .userInteractive, 8)
        // The bursty periodic inventory: below the event-read lane on purpose, which is what actually keeps
        // it from starving a summon's reads.
        axQueryScanQueue = LabeledOperationQueue("axQueryScan", .userInitiated, 6)
        // `.utility` because what runs here is backoff retries plus every call to an app currently quarantined
        // for blowing the 1s messaging timeout: nobody is waiting on any one of them, and donating
        // user-interactive to a wedged app only asks it to beach-ball at high priority.
        axQueryRetryQueue = LabeledOperationQueue("axQueryRetry", .utility, 6)
    }

    /// Run an outgoing AX call, retrying with backoff if the app is unresponsive. `scan: true` routes the
    /// first attempt to the isolated scan pool so a bulk re-scan can't starve event-driven reads. No
    /// throttling — coalesce at the call site if the input self-floods. A request on a key in backoff starts
    /// at once rather than behind the old call's delayed retry, unless its app is quarantined
    /// (`AxCallBook.request`).
    ///
    /// `onGiveUp` runs on the worker thread when the call ends with no answer after the whole retry budget.
    /// A call replaced by a newer request on its key, or dropped with its process, never reports.
    func schedule(key: String, context: String = "", pid: pid_t? = nil, scan: Bool = false,
                  onGiveUp: (() -> Void)? = nil, block: @escaping () throws -> Void) {
        let call = Call(block: block, pid: pid, context: context, scan: scan, onGiveUp: onGiveUp)
        lock.lock()
        let quarantined = pid.map { unresponsivePids.contains($0) } ?? false
        let start = book.request(key, call, pid: pid, quarantined: quarantined)
        lock.unlock()
        if let start { submitToQueue(start) }
    }

    func removeEntries(withPrefix prefix: String) {
        lock.lock()
        book.remove(withPrefix: prefix)
        lock.unlock()
    }

    /// The process ended: lift its quarantine, free its slots, and release every key addressed to it
    /// (`AxCallBook.processExited`).
    func processExited(_ pid: pid_t) {
        lock.lock()
        unresponsivePids.remove(pid)
        slots.removeOwner(pid)
        let restarts = book.processExited(pid)
        lock.unlock()
        restarts.forEach(submitToQueue)
    }

    /// An unresponsive app goes to the retry lane whatever the caller asked for, scan work included, so a
    /// beach-balling app cannot clog the scan lane either.
    private func queueForPid(_ pid: pid_t?, scan: Bool) -> LabeledOperationQueue {
        // under the lock: `unresponsivePids` is mutated from worker threads on every call outcome, and an
        // unsynchronized read of a Set being mutated is a crash, not merely a stale answer
        lock.lock()
        let unresponsive = pid.map { unresponsivePids.contains($0) } ?? false
        lock.unlock()
        if unresponsive { return axQueryRetryQueue }
        return scan ? axQueryScanQueue : axQueryFirstTryQueue
    }

    /// Take one of this pid's `maxInFlightPerPid` slots and run `submit`, or park `submit` until a slot frees.
    /// A call with no pid is unattributable and is never capped.
    private func acquireSlot(_ pid: pid_t?, _ submit: @escaping () -> Void) {
        guard let pid else { return submit() }
        lock.lock()
        let admitted = slots.admit(submit, for: pid)
        lock.unlock()
        if admitted { submit() }
    }

    /// Give the slot back and start the next call waiting on it. Called on EVERY exit from an attempt,
    /// including the one that schedules a retry: a key in backoff must not hold a slot for its whole 60s
    /// budget, or one wedged app's retries would occupy the cap permanently and its other windows would
    /// never be read at all.
    private func releaseSlot(_ pid: pid_t?) {
        guard let pid else { return }
        lock.lock()
        let next = slots.finished(pid)
        lock.unlock()
        next?()
    }

    private func submitToQueue(_ start: AxCallBook<Call>.Start) {
        acquireSlot(start.call.pid) { [self] in
            queueForPid(start.call.pid, scan: start.call.scan).addOperation { [self] in
                attemptBlock(start, retryStartTime: DispatchTime.now().uptimeNanoseconds)
            }
        }
    }

    private func attemptBlock(_ start: AxCallBook<Call>.Start, retryStartTime: UInt64) {
        let (key, generation) = (start.key, start.generation)
        lock.lock()
        let current = book.attemptBegins(key, generation, start.call)
        lock.unlock()
        guard let call = current else { return releaseSlot(start.call.pid) }
        var outcome: Error?
        do { try call.block() } catch { outcome = error }
        lock.lock()
        // the pid's quarantine as this outcome leaves it
        let quarantined = call.pid.map { pid in
            outcome.map { RetryPolicy.marksUnresponsive($0) || unresponsivePids.contains(pid) } ?? false
        } ?? false
        guard let state = book.attemptEnded(key, generation, quarantined: quarantined) else {
            lock.unlock()
            return releaseSlot(call.pid)
        }
        if let pid = call.pid {
            if quarantined { unresponsivePids.insert(pid) } else { unresponsivePids.remove(pid) }
        }
        let step = RetryPolicy.step(after: outcome, elapsedNs: DispatchTime.now().uptimeNanoseconds - retryStartTime,
                                    retryCount: state.retryCount, hasPending: state.hasPending)
        guard case let .retry(delayNs) = step else {
            let next = book.finish(key, generation)
            lock.unlock()
            if step == .giveUp {
                Logger.warning {
                    "AX call timed out after \(RetryPolicy.giveUpAfterNs / 1_000_000_000)s. \(key) \(call.context)"
                }
                // **The quarantine is NOT lifted here.** Clearing it would declare a permanently wedged app healthy
                // every 60s and send its next burst of reads back onto the shared lane. Only a call that SUCCEEDS
                // releases a pid; until then a recovered app pays one slow call.
                call.onGiveUp?()
            }
            releaseSlot(call.pid)
            if let next { submitToQueue(next) }
            return
        }
        book.waitToRetry(key, generation)
        lock.unlock()
        Logger.debug { "Retrying AX call in \(delayNs / 1_000_000)ms. \(key) \(call.context)" }
        releaseSlot(call.pid)
        axQueryRetryQueue.addOperationAfter(deadline: .now() + .nanoseconds(Int(delayNs))) { [self] in
            acquireSlot(call.pid) { [self] in
                axQueryRetryQueue.addOperation { [self] in
                    attemptBlock(AxCallBook<Call>.Start(key: key, generation: generation, call: call),
                                 retryStartTime: retryStartTime)
                }
            }
        }
    }
}
