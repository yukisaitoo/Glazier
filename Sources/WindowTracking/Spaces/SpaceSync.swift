import Cocoa

/// Reads again which Spaces there are and which of them each window is on.
enum SpaceSync {
    private static var fence = SpaceSyncFence()

    static func windowChangedSpace(_ wid: CGWindowID) { fence.windowChangedSpace(wid) }

    /// Refresh Space topology + per-window Space/screen membership via SkyLight, OFF the main thread, then
    /// tell `TrackingHooks.windowsChanged` only if something moved. Never on the way to showing a UI: its CGS
    /// calls block. Throttled, and first in its pass so its correction lands before the best-effort window passes.
    /// Capture on main → query off-main → apply on main, like the reads of `WindowReads`.
    static func run() {
        let mainScreenUuid = Spaces.mainScreenUuid()
        let trackedWids = Windows.list.map(\.cgWindowId)
        let topologySequence = Spaces.beginQuery()
        let syncSequence = fence.issue()
        CgsCallScheduler.run {
            let snapshot = Spaces.query(mainScreenUuid, includeWindowMap: true)
            // The inverted per-Space enumeration can miss a window (e.g. Slack), leaving it absent from
            // the map → empty spaceIds → flagged phantom → hidden ("No windows"). Backfill any tracked wid the
            // map missed with a per-window CGSCopySpacesForWindows (off-main; only the misses pay, usually none).
            var windowToSpacesMap = snapshot.windowToSpacesMap
            var backfillProbe = [String]()
            for wid in trackedWids where windowToSpacesMap[wid] == nil {
                let spaces = CgsCallScheduler.windowSpaces(wid)
                backfillProbe.append("#\(wid)→\(spaces.map { "\($0)" } ?? "noAnswer")")
                if let spaces { windowToSpacesMap[wid] = spaces }
            }
            // CORROBORATE the wids both reads left unplaced: a WindowServer row with a Space type is a second read
            // that disagrees with the empty answer, and the reducer then keeps the last known membership
            // (docs/window-tracking/spaces-and-visibility.md "An empty answer is not a verdict"). One batched IPC,
            // only for the misses, usually none.
            //
            // Deliberately not read as "this window is alive and on a Space". Measured: the WindowServer keeps a full
            // row, `spaceTypeMask` unchanged, for a window CLOSED while its app keeps running. That is enough here
            // because it only ever RETAINS a membership CGS itself reported earlier, and because the phantoms it must
            // not resurrect (Joplin / Sprig / `show:false` Electron) are latched from the two CGS window lists by
            // `cgsWindowListsRead`, whatever their `spaceIds` say.
            let stillUnplaced = trackedWids.filter { windowToSpacesMap[$0]?.isEmpty != false }
            let placedByWindowServer = Set(WindowServerQuery.query(stillUnplaced)
                .filter { $0.spaceTypeMask != 0 }.map { $0.wid })
            Logger.debug { "spacesSync enumerated=\(snapshot.windowToSpacesMap.count)/\(trackedWids.count) "
                + "perWindowProbe=[\(backfillProbe.joined(separator: " "))] "
                + "unplaced=\(stillUnplaced) wsPlaces=\(placedByWindowServer.sorted())" }
            DispatchQueue.main.async {
                // apply the topology first (the reducer's snapshot must see the fresh visible Spaces),
                // then the per-window backfill is the reducer's `.spacesSynced` branch.
                // `queried` is `trackedWids` as captured ABOVE, before the off-main work: windows discovered
                // while this pass ran were never asked about, and the reducer must not read our silence about
                // them as "CGS places them nowhere" (see `.spacesSynced`).
                guard let overtaken = fence.overtaken(syncSequence) else {
                    Logger.debug { "spacesSync drop stale issue=\(syncSequence)" }
                    return
                }
                // nil when a read of the topology alone was issued since: that one is newer, and applied already.
                let topologyChanged = Spaces.applyTopology(snapshot, issuedAt: topologySequence) ?? false
                let windowToSpaces = windowToSpacesMap.filter { !overtaken.contains($0.key) }
                TrackingStateBridge.dispatch(.spacesSynced(windowToSpaces: windowToSpaces,
                    queried: Set(trackedWids).subtracting(overtaken), answered: Set(windowToSpaces.keys),
                    placedByWindowServer: placedByWindowServer,
                    topologyChanged: topologyChanged))
            }
        }
    }
}
