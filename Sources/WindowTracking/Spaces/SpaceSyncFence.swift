import CoreGraphics

/// What of a Space sync's answer still counts when it lands. The sync reads which Space every window is on, off the
/// main thread and over many calls, while windows go on changing Space and further syncs are asked for.
/// Its topology has a fence of its own (`Spaces.applyTopology`), which every read of the topology alone advances too:
/// such a read says nothing about windows, so it takes nothing from a sync still running.
struct SpaceSyncFence {
    private var order = QueryIssueOrder()
    private var changedSinceIssue = Set<CGWindowID>()

    mutating func issue() -> UInt64 {
        changedSinceIssue = []
        return order.issue()
    }

    /// The window server named this window's Space in an event, which is newer than what a running sync has read.
    mutating func windowChangedSpace(_ wid: CGWindowID) {
        changedSinceIssue.insert(wid)
    }

    /// The windows to leave out of the answer. nil: a newer sync was issued, and all of it is out of date.
    func overtaken(_ sequence: UInt64) -> Set<CGWindowID>? {
        order.accepts(sequence) ? changedSinceIssue : nil
    }
}
