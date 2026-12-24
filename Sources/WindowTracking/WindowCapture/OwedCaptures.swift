import CoreGraphics

/// The windows an event asked a capture for that has not run yet. The throttle keeps only the newest request for a
/// window, and one made for an open switcher is dropped when the switcher closes. Without this it would take the
/// event's request with it, and the window would keep its old picture.
struct OwedCaptures {
    private var wids = Set<CGWindowID>()

    mutating func note(_ wid: CGWindowID, _ source: RefreshCausedBy) {
        if source == .refreshUiAfterExternalEvent { wids.insert(wid) }
    }

    /// The source to capture under, for the request that runs. It settles what was owed.
    mutating func take(_ wid: CGWindowID, _ source: RefreshCausedBy) -> RefreshCausedBy {
        wids.remove(wid) == nil ? source : .refreshUiAfterExternalEvent
    }

    mutating func forget(_ wid: CGWindowID) {
        wids.remove(wid)
    }
}
