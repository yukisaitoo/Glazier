import Foundation

/// **The per-key bookkeeping behind `AxCallScheduler`**, without its lock, queues or clock. A key runs one
/// call at a time and keeps only the latest request behind it. Every call that starts gets a new generation,
/// and an attempt whose generation is no longer its key's is stale: it must not run, and its outcome is
/// ignored. The scheduler holds this behind its lock and submits every `Start` it returns.
struct AxCallBook<Call> {
    struct Start {
        let key: String
        let generation: UInt64
        let call: Call
    }

    private struct Entry {
        let generation: UInt64
        /// the process this generation's call is addressed to, so its exit finds the key
        let pid: pid_t?
        var waitingToRetry = false
        var retryCount = 0
        var pending: (call: Call, pid: pid_t?)?
    }

    private var entries = [String: Entry]()
    private var lastGeneration: UInt64 = 0

    /// A request starts now when its key is idle or only waiting out a backoff; the old call's delayed retry then
    /// finds its generation gone. While an attempt is queued or running, the request becomes the key's pending call
    /// instead, so two calls for one key never run at once (but see `processExited`).
    ///
    /// A request for a pid that is `quarantined` waits out the backoff as the pending call and replaces the old one at
    /// its retry, keeping the retry count and budget. Why: docs/window-tracking/calls.md "What an answer means for the
    /// next question".
    mutating func request(_ key: String, _ call: Call, pid: pid_t?, quarantined: Bool = false) -> Start? {
        guard var entry = entries[key], !entry.waitingToRetry || (quarantined && entry.pid == pid) else {
            return start(key, call, pid)
        }
        entry.pending = (call, pid)
        entries[key] = entry
        return nil
    }

    /// The call an attempt runs: its own, or the pending request that replaces it at a retry. Nil for a stale
    /// attempt, which must not run. A retry that runs ends the backoff wait, so a request arriving during it
    /// queues behind it.
    mutating func attemptBegins(_ key: String, _ generation: UInt64, _ call: Call) -> Call? {
        guard var entry = entries[key], entry.generation == generation else { return nil }
        let replacement = entry.waitingToRetry ? entry.pending?.call : nil
        if replacement != nil { entry.pending = nil }
        entry.waitingToRetry = false
        entries[key] = entry
        return replacement ?? call
    }

    /// The finished attempt's retry count, and whether a request behind it may start now: not one for the
    /// same quarantined pid, which waits out the backoff (`request`). `quarantined` says whether the
    /// attempt's pid is marked unresponsive after its outcome. Nil for a stale attempt.
    func attemptEnded(_ key: String, _ generation: UInt64,
                      quarantined: Bool = false) -> (retryCount: Int, hasPending: Bool)? {
        guard let entry = entries[key], entry.generation == generation else { return nil }
        guard let pending = entry.pending else { return (entry.retryCount, false) }
        return (entry.retryCount, !(quarantined && pending.pid == entry.pid))
    }

    mutating func waitToRetry(_ key: String, _ generation: UInt64) {
        guard entries[key]?.generation == generation else { return }
        entries[key]?.waitingToRetry = true
        entries[key]?.retryCount += 1
    }

    /// The call is done for good: its key is released, or its pending request starts.
    mutating func finish(_ key: String, _ generation: UInt64) -> Start? {
        guard let entry = entries[key], entry.generation == generation else { return nil }
        guard let pending = entry.pending else {
            entries[key] = nil
            return nil
        }
        return start(key, pending.call, pending.pid)
    }

    mutating func remove(withPrefix prefix: String) {
        for key in entries.keys where key.hasPrefix(prefix) {
            entries[key] = nil
        }
    }

    /// **A process exit releases every key addressed to it**, whatever its call is doing. The exit drops the
    /// calls parked on the process's in-flight cap, and nothing else would ever finish their keys: the next
    /// request for one would only become a pending call that never runs (the Dock's fixed keys after a Dock
    /// restart, any per-pid key after pid reuse). A pending request addressed to another process starts now,
    /// even while the dead process's call may still be blocked in it; that call can only fail, and its
    /// outcome is ignored. A pending request addressed to the dead process on another process's key (the
    /// Dock's keys, `badges`) is dropped: it could only run against a dead target.
    mutating func processExited(_ pid: pid_t) -> [Start] {
        var restarts = [Start]()
        for (key, entry) in entries where entry.pid != pid && entry.pending?.pid == pid {
            entries[key]?.pending = nil
        }
        for (key, entry) in entries where entry.pid == pid {
            guard let pending = entry.pending, pending.pid != pid else {
                entries[key] = nil
                continue
            }
            restarts.append(start(key, pending.call, pending.pid))
        }
        return restarts
    }

    private mutating func start(_ key: String, _ call: Call, _ pid: pid_t?) -> Start {
        lastGeneration += 1
        entries[key] = Entry(generation: lastGeneration, pid: pid)
        return Start(key: key, generation: lastGeneration, call: call)
    }
}
