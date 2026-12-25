/// Bounds private AXUIElementID traversal by elapsed time, not by an ID ceiling: callers that start at zero
/// must be able to reach high, sparse IDs while time remains. An IPC already in flight may finish after the
/// budget, but no subsequent IPC starts once the deadline has been observed.
enum AxTraversalPolicy {
    static let budgetMs: Double = 250

    /// How far BELOW an app's lowest known element id a sweep starts. Sized against the measured throughput
    /// (~9.7k ids per 250ms budget) so one attempt still covers a good stretch ABOVE the anchor too.
    static let scanMargin: UInt64 = 4000

    /// Where a sweep starts decides whether it finds anything, because it covers a window of the id space and never
    /// the space: a margin below the app's lowest known element. An app numbers
    /// a window's element when it makes the window, so its windows lie close together. The measurements are in
    /// docs/window-tracking/calls.md "Searching an app's elements by number".
    static func scanStart(lowestKnownId: UInt64?) -> UInt64 {
        guard let anchor = lowestKnownId else { return 0 }
        return anchor > scanMargin ? anchor - scanMargin : 0
    }

    static func mayStartIpc(elapsedMs: Double) -> Bool {
        elapsedMs < budgetMs
    }

    /// Only fully inspected ids advance the resume cursor. A deadline refused between two IPCs leaves
    /// that candidate for the next slice.
    static func scan<Candidate>(from startId: UInt64, elapsedMs: @escaping () -> Double,
                                candidate: (UInt64) -> Candidate?,
                                inspect: (Candidate, () -> Bool) -> Bool) -> UInt64 {
        for id in startId..<UInt64.max {
            guard mayStartIpc(elapsedMs: elapsedMs()) else { return id }
            var interrupted = false
            var stop = false
            if let element = candidate(id) {
                stop = inspect(element) {
                    let allowed = mayStartIpc(elapsedMs: elapsedMs())
                    interrupted = interrupted || !allowed
                    return allowed
                }
            }
            guard !interrupted else { return id }
            if stop { return id + 1 }
        }
        return UInt64.max
    }
}
