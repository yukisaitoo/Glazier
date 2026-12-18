import Foundation

/// When to read the permissions again after a read that gave no answer.
///
/// A Screen Recording check that times out is unknown, not a denial: the last known status is kept and the
/// check is retried after 1, 2 and 4 seconds. It stops after three retries, or at once after a known answer.
/// A new permission event or user choice calls `begin()`, which replaces the pending retry and starts a new
/// budget. A pending retry compares `generation` with the one it was scheduled under and does nothing if they
/// differ. There is no idle polling.
struct PermissionCheckRetry {
    private(set) var generation = UInt64(0)
    private var attempt = 0

    mutating func begin() {
        generation += 1
        attempt = 0
    }

    mutating func nextDelay(unknown: Bool) -> TimeInterval? {
        guard unknown else {
            begin()
            return nil
        }
        guard attempt < 3 else { return nil }
        let delay = TimeInterval(1 << attempt)
        attempt += 1
        return delay
    }
}
