import Cocoa

class Applications {
    static var list = [Application]()
    static var frontmostPid = NSWorkspace.shared.frontmostApplication?.processIdentifier
    // Discovery, attribute reads and WindowServer state deliberately have no clock throttle. Measured over
    // 12 lifecycle/Space/tab/volume scenarios, a shared 200ms gate suppressed only 3 of 50 requests,
    // delayed 12 by 203-210ms, and guarded model writes costing 0.21ms mean / 0.84ms max. They are coalesced
    // instead (`AxCallScheduler`, `BatchCoalescer`).
    // ≤1 model update per window per 200ms for titles an app pushes (`applyObservedTitle`)
    static let titleThrottler = ThrottlerWithKey(delayInMs: 200)
    // ≤1 full window-inventory scan per second (on switcher show)
    static let fullRescanThrottler = Throttler(delayInMs: 1000)
    // ≤1 Dock-badge fetch per second
    static let dockBadgeThrottler = Throttler(delayInMs: 1000)
    /// Surfaces the inventory sweep could not acquire an AX element for, with the app window-set version it
    /// failed at and how many attempts that situation has spent (`SurfaceAcquisitionPolicy`). Keyed by wid;
    /// the pid rides along so an app quitting can drop its entries. Cleared on a successful acquisition, on
    /// window removal, on app quit, and whenever the WindowServer stops listing the wid at all.
    private static var failedAcquisitions = [CGWindowID: (pid: pid_t, situation: UInt64, attempts: Int)]()
    /// Re-asks made by `retryAcquisition`, per wid. Dropped on success, at the limit, and whenever the
    /// WindowServer stops listing the wid.
    private static var acquisitionRetries = [CGWindowID: Int]()
    private static let acquisitionRetryLimit = 3
    private static let acquisitionRetryDelay = 0.25
    /// Longer than any app that answers takes, and short enough that a window has rarely been moved since.
    private static let acquisitionRowLifetime: TimeInterval = 1
    private struct PendingAxCreation {
        let pid: pid_t
        let element: AXUIElement
        let expiresAt: TimeInterval
    }
    private static var pendingAxCreations = [CGWindowID: PendingAxCreation]()
    private static let pendingAxCreationLifetime: TimeInterval = 2

    /// Pids the discovery path has already refused, and what they were refused as. Read through
    /// `ApplicationVerdictCache.refusalStillAnswers`, which owns both rules (discovery-only, bundle id must
    /// still match) and says why each is load-bearing. Dropped in `removeRunningApplications` when the exiting
    /// process still reports its pid; one reporting -1 keeps its entry until the pid's next owner is classified
    /// with a different bundle id.
    private static var refusedByDiscovery = [pid_t: RefusedApplication]()
    private static var latestWindowServerScan: UInt64 = 0

    static func noteAcquisitionFailed(_ wid: CGWindowID, _ pid: pid_t, _ situation: UInt64) {
        // The sweep already refuses to ask in the dark (`refreshWindowsViaWindowServer`); this is the same
        // rule for a batch issued while the screen was up that lands after it locked. It has to hold here
        // too, because giving up also CONDEMNS a window below, and a locked screen is the one moment where
        // an app answering "no windows" means nothing.
        guard !ScreenLockEvents.isScreenLocked else { return }
        let previous = failedAcquisitions[wid]
        let attempts = SurfaceAcquisitionPolicy.attemptsAfterFailure(
            previousAttempts: previous?.attempts ?? 0, sameSituation: previous?.situation == situation)
        failedAcquisitions[wid] = (pid, situation, attempts)
        guard SurfaceAcquisitionPolicy.hasGivenUp(attempts: attempts) else { return }
        Windows.dropUndescribedAttentionAdmission(wid)
    }

    static func forgetAcquisitionFailure(_ wid: CGWindowID) {
        failedAcquisitions[wid] = nil
    }

    /// Every verdict the sweep reached about one process, dropped. Its two callers are the two moments a
    /// verdict about that process stops meaning anything: it exited, or it started answering accessibility
    /// after answering nothing, which is the moment its windows may be acquirable at last
    /// (`AxObserverRegistry.applySubscriptionResult`).
    static func forgetAcquisitionFailures(pid: pid_t) {
        failedAcquisitions = failedAcquisitions.filter { $0.value.pid != pid }
    }

    static func initialDiscovery() {
        addRunningApplications(NSWorkspace.shared.runningApplications)
        RunningApplicationsEvents.observe()
    }

    /// The four correction passes, fired together behind the fixed throttle.
    static func manuallyRefreshAllWindows() {
        fullRescanThrottler.throttleOrProceed {
            syncSpacesState()
            refreshWindowsViaWindowServer()
            reviewExistingWindows()
            discardDeadPhantomWindows()
        }
    }

    /// A window can die before discovery subscribes to its destroy event (804), leaving a phantom behind.
    /// Only queried windows that are still phantom when the answer lands may be discarded. A query failure
    /// cannot establish absence; live windows with empty Space membership (e.g. Slack) must be kept.
    static func discardDeadPhantomWindows() {
        let phantomWids = Windows.list.filter(\.isPhantom).map(\.cgWindowId)
        guard !phantomWids.isEmpty else { return }
        let queriedWids = Set(phantomWids)
        CgsCallScheduler.existingWindowIds(among: phantomWids) { alive in
            guard let alive else { return }
            let dead = Windows.list.filter { $0.isPhantom && queriedWids.contains($0.cgWindowId) && !alive.contains($0.cgWindowId) }
            guard !dead.isEmpty else { return }
            Logger.debug { "remove phantomSweep count=\(dead.count) \(dead.map { $0.debugId })" }
            Windows.removeWindows(dead)
            // CGS itself says these wids no longer exist, so unlike every other removal there is nothing left
            // to come back; drop the opt-in `removeWindows` deliberately keeps.
            dead.forEach { WindowServerEvents.unsubscribe($0.cgWindowId) }
        }
    }

    private static var spaceSync = SpaceSyncFence()

    static func windowChangedSpace(_ wid: CGWindowID) { spaceSync.windowChangedSpace(wid) }

    /// Refresh Space topology + per-window Space/screen membership via SkyLight, OFF the main thread, then
    /// tell `TrackingHooks.windowsChanged` only if something moved. Never on the way to showing a UI: its CGS
    /// calls block. Throttled, and first in its pass so its correction lands before the best-effort window passes.
    /// Capture on main → query off-main → apply on main, like the other cross-thread refreshes here.
    static func syncSpacesState() {
        let mainScreenUuid = Spaces.mainScreenUuid()
        let trackedWids = Windows.list.map(\.cgWindowId)
        let spacesHeldWhenAsked = RescanAudit.heldSpaces()
        let topologySequence = Spaces.beginQuery()
        let syncSequence = spaceSync.issue()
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
                guard let overtaken = spaceSync.overtaken(syncSequence) else {
                    Logger.debug { "spacesSync drop stale issue=\(syncSequence)" }
                    return
                }
                // nil when a read of the topology alone was issued since: that one is newer, and applied already.
                let topologyChanged = Spaces.applyTopology(snapshot, issuedAt: topologySequence) ?? false
                let windowToSpaces = windowToSpacesMap.filter { !overtaken.contains($0.key) }
                RescanAudit.spacesLanded(windowToSpaces, asked: spacesHeldWhenAsked)
                TrackedWindowStateBridge.dispatch(.spacesSynced(windowToSpaces: windowToSpaces,
                    queried: Set(trackedWids).subtracting(overtaken), answered: Set(windowToSpaces.keys),
                    placedByWindowServer: placedByWindowServer,
                    topologyChanged: topologyChanged))
            }
        }
    }

    /// Window discovery inventories every WindowServer surface, then acquires AX semantics only for plausible
    /// parentless destinations. A background tab is on no Space, so no sweep lists it, and one the user has not gone to
    /// yet stays unknown.
    static func refreshWindowsViaWindowServer() {
        // the all-Space wid list comes from ONE CGSCopyWindowsWithOptionsAndTags call over every Space
        // (verified to match the per-Space fan-out), not a second windowToSpacesMap rebuild — syncSpacesState
        // owns the per-window membership map; here we only need the wid set.
        let allSpaceIds = Spaces.idsAndIndexes.map { $0.0 }
        guard !allSpaceIds.isEmpty else { return }
        latestWindowServerScan += 1
        let scanSequence = latestWindowServerScan
        let inventorySequence = WindowSurfaceInventory.beginSnapshot()
        let queriedWids = Set(Windows.list.map(\.cgWindowId))
        CgsCallScheduler.run {
            // No answer is not an empty desktop: this pass drops what the lists leave out. The next pass asks again.
            guard let allSpaceWids = CgsCallScheduler.windowsInSpaces(allSpaceIds, true),
                  let visibleSpaceWids = CgsCallScheduler.windowsInSpaces(allSpaceIds, false) else { return }
            // phantom detection reuses this same all-Space fetch: a wid CGS omits from "visible" but keeps in
            // "all" is alive-but-hidden.
            let visibleWids = Set(visibleSpaceWids)
            let allWids = Set(allSpaceWids)
            let rawWindows = WindowServerQuery.query(allSpaceWids)
            DispatchQueue.main.async {
                guard scanSequence == latestWindowServerScan else {
                    Logger.debug { "windowScan drop stale issue=\(scanSequence) latest=\(latestWindowServerScan)" }
                    return
                }
                WindowSurfaceInventory.replace(rawWindows, issuedAt: inventorySequence)
                // Consume the inventory's accepted version of each row. A targeted query may have updated
                // one after this snapshot was issued; feeding the original answer onward would bypass the
                // very ordering fence `replace` just applied.
                let acceptedRawWindows = rawWindows.compactMap { WindowSurfaceInventory.raw($0.wid) }
                Windows.reevaluatePhysicalEvidence(acceptedRawWindows)
                // Drain the confirmed-closed tombstones against the two lists we just fetched, BEFORE they
                // gate anything: a wid CGS lists as visible again is genuinely back (a reopened window is
                // untagged, wherever its Space), and a wid CGS finally forgot is gone for good. What's left is
                // exactly the corpse case — closed, yet still lingering in the all-Space list. No clock
                // involved, and no event-driven path is gated: an order-in / focus for the wid reaches
                // `discoverWindow` as it always did.
                WindowCloseConfirmation.prune(listed: allWids, visible: visibleWids)
                // Same reconcile for the opt-in dedup set: this enumeration is the only place that sees which
                // wids still exist, and destroy events don't erase reliably.
                WindowServerEvents.pruneSubscriptions(allWids)
                // **Nothing is asked in the dark, and nothing is concluded from it.** A locked screen makes every app
                // publish zero windows, so a sweep that runs then acquires nothing and spends the surface budget on
                // every window on the machine. A quiescent background app never moves its window set to earn another
                // try, so its windows would stay out of the list once the screen is back (measured 2026-09-13). Read
                // once, so the whole pass judges against one verdict rather than a flag that can flip mid-enumeration.
                let screenIsDark = ScreenLockEvents.isScreenLocked
                var acquisitionRequests = [(raw: WsRawWindow, app: Application, situation: UInt64)]()
                for raw in acceptedRawWindows {
                    let physical = PhysicalSurface(raw)
                    guard WindowAdmissionResolver.shouldAcquireSemantics(physical) ||
                            Windows.byWindowId[raw.wid]?.admissionEvidence == .attention else { continue }
                    WindowServerEvents.subscribe(raw.wid)
                    guard let app = findOrCreate(raw.pid) else { continue }
                    // tracked windows AX has described stay fresh via the WS event stream
                    // (geometry/min/fullscreen) + reviewExistingWindows (title); discovery only ACQUIRES
                    // genuinely-new windows, and ones only attention vouched for (`applyDiscoveredChain`).
                    guard Windows.byWindowId[raw.wid]?.semanticSurface == nil else { continue }
                    guard !WindowCloseConfirmation.confirmedClosed.contains(raw.wid) else { continue }
                    guard !screenIsDark else { continue }
                    // A surface that has failed to acquire three times at this app's current window set is
                    // not asked a fourth time. Eligible surfaces are collected here and grouped by pid below,
                    // so one app pays at most one 250ms traversal for the whole inventory pass rather than one
                    // per wid. Event-driven discovery is untouched.
                    let situation = Windows.appWindowSetVersion[raw.pid] ?? 0
                    let previousAttempt = failedAcquisitions[raw.wid]
                    guard SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: previousAttempt?.situation,
                        attempts: previousAttempt?.attempts ?? 0, situation: situation) else { continue }
                    acquisitionRequests.append((raw, app, situation))
                }
                RescanAudit.rescanLanded(rawWindows, wanted: acquisitionRequests.map { $0.raw.wid })
                scheduleSurfaceAcquisitions(acquisitionRequests)
                // Bound the failure table by the same enumeration that gates everything else here: a wid the
                // WindowServer no longer lists can never be swept again, so its record is dead weight.
                failedAcquisitions = failedAcquisitions.filter { allWids.contains($0.key) }
                acquisitionRetries = acquisitionRetries.filter { allWids.contains($0.key) }
                // phantom detection reuses this same all-Space fetch; the per-window verdicts + latches are
                // the reducer's `.cgsWindowListsRead` branch
                TrackedWindowStateBridge.dispatch(.cgsWindowListsRead(visible: visibleWids, all: allWids,
                    queried: queriedWids))
            }
        }
    }

    /// One inventory request per PROCESS, because every requested wid is tested by the same AXUIElementID
    /// sequence. The scheduler key also coalesces a newer inventory arriving while this process's traversal is
    /// in flight. Each unresolved wid keeps its own situation-keyed retry record; batching changes cost, not
    /// eligibility or the meaning of a failure.
    private static func scheduleSurfaceAcquisitions(_ requests: [(raw: WsRawWindow, app: Application, situation: UInt64)]) {
        WindowSurfaceInventory.beginAcquisitions(requests.map { $0.raw.wid })
        for (pid, batch) in Dictionary(grouping: requests, by: { $0.raw.pid }) {
            let app = batch[0].app, situation = batch[0].situation
            let rows = batch.map { $0.raw }
            // the batch's most-tried surface picks the attempt (`SurfaceAcquisitionPolicy.traversalStart`)
            let attemptsSpent = batch.map { request in
                failedAcquisitions[request.raw.wid].flatMap { $0.situation == situation ? $0.attempts : nil } ?? 0
            }.max() ?? 0
            let knownIds = Windows.list.filter { $0.application.pid == pid }.compactMap { $0.axUiElement?.id() }
            AxCallScheduler.shared.schedule(key: "pid-\(pid)-surface-acquire", context: app.debugId, pid: pid, scan: true) {
                var elements = [CGWindowID: AXUIElement](), timeout: AxError?
                do {
                    elements = try WindowElementAcquisition.elements(for: rows, pid: pid,
                        route: .otherSpaceViaBruteForce, knownIds: knownIds, attemptsSpent: attemptsSpent)
                } catch { timeout = .appUnresponsiveDoNotRetry }
                // An app that answers accessibility and hangs now would spend its attempts on the hang and be given
                // up on. One that has never answered is counted: giving up is what drops the windows it never
                // described, and its first answer clears the count.
                let isHung = timeout != nil && AxObserverRegistry.hasAnswered(pid)
                DispatchQueue.main.async { [elements] in
                    for request in batch {
                        guard elements[request.raw.wid] != nil else {
                            // Recorded against the situation the batch was ISSUED at, not the one current
                            // when its shared 250ms traversal finished.
                            if !isHung { noteAcquisitionFailed(request.raw.wid, pid, request.situation) }
                            WindowSurfaceInventory.finishAcquisition(request.raw.wid)
                            continue
                        }
                        failedAcquisitions[request.raw.wid] = nil
                    }
                }
                for request in batch {
                    guard let element = elements[request.raw.wid] else { continue }
                    addDiscoveredWindow(element, request.raw, request.app)
                }
                if let timeout { throw timeout }
            }
        }
    }

    /// Acquire and classify a newly-discovered surface. WindowServer-owned facts (geometry, level,
    /// fullscreen) come from the snapshot `raw`; AX is read for what WS can't give cleanly — subrole/role
    /// (admission), title (AX title is preferred) and the main flag.
    /// Used for windows AX has not described yet (the sweep, `discoverWindow`). Its
    /// scheduler key is its own: a key keeps only its latest pending call and a replaced call never runs, so a
    /// title refresh sharing the key would drop this discovery, and with it `finishAcquisition` and
    /// `.discoveryLanded`.
    static func addDiscoveredWindow(_ element: AXUIElement, _ discoveredRaw: WsRawWindow, _ app: Application) {
        let wid = discoveredRaw.wid
        AxCallScheduler.shared.schedule(key: "wid-\(wid)-discover", context: app.debugId, pid: app.pid, scan: true) { [weak app] in
            // Enqueued after the successful model write below, or immediately when this attempt fails.
            // A retrying app must not keep `isDiscoveryPending` true until its full retry budget expires.
            defer { DispatchQueue.main.async { WindowSurfaceInventory.finishAcquisition(wid) } }
            guard let app else { return }
            let keys = [kAXTitleAttribute, kAXSubroleAttribute, kAXRoleAttribute, kAXMainAttribute] + titleBarButtonKeys
            let a = try element.attributes(keys, pid: app.pid)
            let semantic = SemanticSurface(title: a.title, subrole: a.subrole, role: a.role, isMain: a.isMain,
                titleBarButtons: titleBarButtons(a, element, app.pid))
            let raw = currentRaw(discoveredRaw)
            let isFullscreen = WsWindowState.isFullscreen(raw)
            // Both from the SAME WindowServer snapshot this discovery already holds. Minimized is the WS
            // minimized tag, not an AX read, so a busy app cannot delay it; the tag is distinct from the
            // ordered-out bit, which is also cleared for closing, app-hidden and other-Space windows.
            let isMinimized = WsWindowState.isMinimized(raw)
            // Resolve the window's REAL Space(s) now, off-main. Window.init defaults spaceIds to the current
            // Space (it runs on main and must avoid this blocking CGS call); for an other-Space window
            // that default is wrong, and the first post-show syncSpacesState would then correct it → a visible
            // reflow on the first summon (misaligned space numbers / shifted title). Setting it right here makes
            // that later correction a no-op.
            // A nil answer says nothing. Keep it distinct from a completed empty answer: discovery can use
            // the latter as Space-less evidence, while a later sync is responsible for filling an unknown.
            let spaceMembership = CgsCallScheduler.windowSpaces(wid).map { SpaceMembershipObservation.known($0) } ?? .unavailable
            DispatchQueue.main.async { [weak app] in
                guard let app else { return }
                // The shell's job ends at acquisition + raw-fact ingestion: findOrCreate applies the AX/WS
                // attributes (and appends a genuinely-new window). Everything decided AFTER that — the
                // pending-removal consume, the MRU promotion, the Space override for background tabs — is the
                // reducer's `.discoveryLanded` branch. A surface not admitted yet still dispatches, so the reducer's pending-removal marker stays self-draining.
                let (window, newlyTracked) = Windows.findOrCreate(element, raw, app, semantic, isFullscreen, isMinimized)
                let pending = consumePendingAxCreation(wid: wid, pid: app.pid)
                if let pending { window?.rebindAxElement(pending.element) }
                TrackedWindowStateBridge.dispatch(.discoveryLanded(wid: wid, accepted: window != nil,
                    newlyTracked: newlyTracked, spaceMembership: spaceMembership, isOrderedIn: WsWindowState.isVisible(raw)))
                // `raw` was read before the Spaces were, and it has just replaced the frame of any event since. It also
                // holds what no other read brings for a window that was open at launch: an alpha of 0.
                if window != nil { updateWindowStatesViaWindowServer([wid]) }
            }
        }
    }

    /// Read with every window description (discovery and the title refresh), so the buttons follow a window
    /// whose title bar changes.
    private static let titleBarButtonKeys = [kAXCloseButtonAttribute, kAXMinimizeButtonAttribute,
                                             kAXFullScreenButtonAttribute, kAXFullscreenAttribute]

    /// A window that is itself fullscreen keeps all three: a dialog or panel can't be, and what a hidden title
    /// bar reports has not been measured.
    private static func titleBarButtons(_ a: AxAttributes, _ element: AXUIElement, _ pid: pid_t) -> TitleBarButtons {
        guard a.isFullscreen != true else { return .all }
        return .offered(closeButton: a.closeButton != nil, minimizeButton: a.minimizeButton != nil,
            fullScreenButton: a.fullScreenButton != nil,
            minimizeSettable: { element.isSettable(kAXMinimizedAttribute, pid: pid) },
            fullScreenSettable: { element.isSettable(kAXFullscreenAttribute, pid: pid) })
    }

    /// **The surface is judged as it is when accessibility describes it, not as it was when the sweep listed
    /// it.** Chrome keeps its find bar alive while it is closed: ordered out, parentless, and absent from
    /// accessibility, so the sweep keeps asking for it. Reopened, it is a child of its browser window and
    /// accessibility answers for it (`AXWindow` titled "Find in page …") while the row from the sweep still
    /// reads parentless, so judging that row would admit it as a second Chrome window.
    private static func currentRaw(_ raw: WsRawWindow) -> WsRawWindow {
        WindowServerQuery.query([raw.wid]).first ?? raw
    }

    /// WindowServer-driven per-window state refresh (geometry + fullscreen), replacing the AX attribute read
    /// on move/resize/visibility events and the Space-change fullscreen re-read. ONE batched WS query for the
    /// whole wid set, off-main, and applied in one UI reconcile. Minimized comes from WindowServer tags.
    /// One batch runs at a time; arrivals during it form one follow-up batch. Apply the completed answer
    /// before starting that follow-up, so sustained resize input cannot supersede every result. A newer
    /// semantic event fences its window out of the answer before inventory or reducer state can be written.
    private static let windowStateReads = BatchCoalescer<CGWindowID> { wids, finish in
        readWindowStatesViaWindowServer(Array(wids), finish)
    }

    static func updateWindowStatesViaWindowServer(_ wids: [CGWindowID]) {
        windowStateReads.request(Set(wids))
    }

    /// The windows left the model.
    static func dropWindowStateReads(_ wids: [CGWindowID]) {
        windowStateReads.invalidate(Set(wids))
    }

    /// `input` is newer than any read still running for its windows. Those reads are dropped, and asked for again
    /// where nothing else asks.
    static func invalidateWindowStateReads(for input: ReducerInput) {
        let dropped = windowStateReads.invalidate(input.invalidatedWindowStateReads)
        if input.leavesItsWindowsUnread { windowStateReads.request(dropped) }
    }

    private static func readWindowStatesViaWindowServer(_ wids: [CGWindowID], _ finish: @escaping () -> Void) {
        CgsCallScheduler.run {
            let raws = WindowServerQuery.query(wids)
            // decode off-main; the apply (geometry writes, re-render/re-capture decisions) is the
            // reducer's `.windowServerStateRead` branch
            let decoded = raws.map { raw in
                (raw, WsWindowSnapshot(wid: raw.wid, position: raw.bounds.origin, size: raw.bounds.size,
                    isFullscreen: WsWindowState.isFullscreen(raw), isVisible: WsWindowState.isVisible(raw),
                    isMinimized: WsWindowState.isMinimized(raw), alpha: raw.alpha))
            }
            DispatchQueue.main.async {
                defer { finish() }
                let fresh = decoded.filter { windowStateReads.accepts($0.0.wid) && Windows.byWindowId[$0.0.wid] != nil }
                guard !fresh.isEmpty else { return }
                Windows.reevaluatePhysicalEvidence(fresh.map { $0.0 })
                TrackedWindowStateBridge.dispatch(.windowServerStateRead(fresh.map { $0.1 }))
            }
        }
    }

    /// An app announced one of its window elements (`AxObserverRegistry.windowCreated`). Two things, both
    /// idempotent: make sure the wid is tracked, and refresh the cached element with the live one the
    /// notification handed over.
    static func applyObservedWindowCreated(wid: CGWindowID, pid: pid_t, element: AXUIElement) {
        guard let window = Windows.byWindowId[wid] else {
            // Not tracked yet. The WindowServer's 811 is normally first and discovery is already in flight;
            // this covers what 811 does not emit at all — a retained window shown again, and a background tab
            // becoming selected for the first time.
            let expiresAt = ProcessInfo.processInfo.systemUptime + pendingAxCreationLifetime
            pendingAxCreations[wid] = PendingAxCreation(pid: pid, element: element, expiresAt: expiresAt)
            DispatchQueue.main.asyncAfter(deadline: .now() + pendingAxCreationLifetime) {
                guard pendingAxCreations[wid]?.pid == pid,
                      pendingAxCreations[wid]?.expiresAt == expiresAt else { return }
                pendingAxCreations[wid] = nil
            }
            return discoverWindow(wid)
        }
        guard window.application.pid == pid else { return }
        window.rebindAxElement(element)
    }

    /// **The element every OTHER notification arrives holding, offered to a window that has none.** Nothing in
    /// AppKit's posting path consults a Space, so an app announcing a window on another Space hands over that window's
    /// element (measured cross-process on macOS 26.6.2: it carries the right wid, reads its attributes, and accepts
    /// writes for as long as the window lives). The alternative is the brute-force sweep.
    ///
    /// **Only for a window with no element**, deliberately. Adopting on every focus change would pay the role read
    /// below on the hot path for nothing: a window Glazier already resolved keeps its element when it moves to another
    /// Space. Staleness has its own repair (`Window.raiseHealingStaleElement`).
    ///
    /// **The role read is not optional.** A descendant answers with its window's wid too: Chrome posts
    /// `AXTitleChanged` with an `AXStaticText`, and binding that would send every later read and AX action to a text
    /// node.
    static func applyObservedElement(wid: CGWindowID, pid: pid_t, element: AXUIElement, source: String) {
        guard let window = Windows.byWindowId[wid], window.application.pid == pid,
              window.axUiElement == nil else { return }
        AxCallScheduler.shared.schedule(key: "wid-\(wid)-adopt", context: window.application.debugId, pid: pid) {
            let role = try element.attributes([kAXRoleAttribute], pid: pid).role
            guard BruteForceWindowMatch.isTargetWindowRoot(candidateWid: wid, candidateRole: role,
                targetWid: wid) else { return }
            DispatchQueue.main.async {
                guard let window = Windows.byWindowId[wid], window.application.pid == pid,
                      window.axUiElement == nil else { return }
                Logger.debug { "axAdopt #\(wid) pid=\(pid) src=\(source)" }
                window.rebindAxElement(element)
            }
        }
    }

    private static func consumePendingAxCreation(wid: CGWindowID, pid: pid_t) -> PendingAxCreation? {
        guard let pending = pendingAxCreations.removeValue(forKey: wid), pending.pid == pid,
              pending.expiresAt > ProcessInfo.processInfo.systemUptime else { return nil }
        return pending
    }

    /// Physical events and attention signals name specific windows for discovery. Batch their initial query
    /// without a full inventory; `Window.init` seeds the app's per-process focus fact after append.
    private static let discoveryReads = BatchCoalescer<CGWindowID> { wids, finish in
        let query = WindowSurfaceInventory.beginQuery()
        CgsCallScheduler.run {
            let roots = Dictionary(uniqueKeysWithValues: WindowServerQuery.query(Array(wids)).map { ($0.wid, $0) })
            let chains = wids.map { wid in
                (wid, WindowParentChain.resolve(wid) { wids.contains($0) ? roots[$0] : WindowServerQuery.query([$0]).first })
            }
            DispatchQueue.main.async {
                defer { finish() }
                for (wid, chain) in chains { applyDiscoveredChain(wid, chain, issuedAt: query) }
                WindowSurfaceInventory.endQuery(query)
            }
        }
    }

    static func discoverWindow(_ wid: CGWindowID) {
        discoveryReads.request([wid])
    }

    private static func applyDiscoveredChain(_ wid: CGWindowID, _ chain: WindowParentChain.Resolution, issuedAt: UInt64) {
        WindowSurfaceInventory.upsert(chain.rows, issuedAt: issuedAt)
        // Read back, because the inventory refuses a row whose window closed since the question was asked.
        guard let raw = chain.rows.last.flatMap({ WindowSurfaceInventory.raw($0.wid) }) else { return }
        for parent in chain.rows.dropFirst() { WindowServerEvents.subscribe(parent.wid) }
        if chain.stop != .root {
            Logger.warning { "stopped WindowServer parent chain for #\(wid) at #\(raw.wid): \(chain.stop)" }
        }
        guard WindowAdmissionResolver.shouldAcquireSemantics(PhysicalSurface(raw)) ||
                Windows.byWindowId[raw.wid]?.admissionEvidence == .attention else { return }
        // Opt in HERE, not on the raw 811: the physical acquisition verdict is only known once the
        // query above answers, and subscribing before it put every menu, tooltip and Dock indicator
        // on our per-window stream.
        //
        // The cost is a gap: this wid's per-window events are unheard between its create and this
        // line. Nothing measurable is lost in it: the WindowServer sends a new window's first event no
        // sooner (docs/research/windows.md, "A new window sends no event of its own in its first
        // 7 ms").
        //
        // It is also survivable by construction: everything discovery needs is read fresh here, and
        // exact attention arriving inside the gap waits for this wid to have a model object before it
        // commits. The per-app discovery seed covers an already-front app at cold start.
        // Deliberately before the guards below — a window AX rejects must stay subscribed.
        WindowServerEvents.subscribe(raw.wid)
        // A window kept on WindowServer evidence alone must NOT block its own re-acquisition: it is
        // tracked, so an "already tracked, nothing to do" guard would leave it unverified and
        // unshown for good. Proceed until AX has described it, not merely until it has an element: an
        // element adopted from a notification (`applyObservedElement`) only had its role read, and skipping
        // here then kept a surface admission rejects on its subrole, e.g. Little Arc's `AXSystemDialog`.
        guard Windows.byWindowId[raw.wid]?.semanticSurface == nil,
              let app = findOrCreate(raw.pid) else { return }
        let issuedAt = ProcessInfo.processInfo.systemUptime
        AxCallScheduler.shared.schedule(key: "wid-\(raw.wid)-acquire", context: app.debugId, pid: raw.pid, scan: true) {
            switch WindowElementAcquisition.outcome(for: raw.wid, pid: raw.pid, route: .currentSpaceViaApplicationWindows) {
            case .found(let element):
                DispatchQueue.main.async { acquisitionRetries[raw.wid] = nil }
                // The app hung first, so `raw` is from before. It answers now: start over with a fresh row.
                guard ProcessInfo.processInfo.systemUptime - issuedAt < acquisitionRowLifetime else {
                    return DispatchQueue.main.async { discoverWindow(raw.wid) }
                }
                addDiscoveredWindow(element, raw, app)
            // A hung app gets the scheduler's minute. The few quick retries are for an app that is still setting
            // its window up, and would run out during the hang.
            case .busy where AxObserverRegistry.hasAnswered(raw.pid): throw AxError.appUnresponsive
            case .busy:
                DispatchQueue.main.async { retryAcquisition(raw.wid) }
                throw AxError.appUnresponsiveDoNotRetry
            case .absent, .noAnswer: DispatchQueue.main.async { retryAcquisition(raw.wid) }
            }
        }
    }

    /// An app describes a window it created a moment ago only once it has set it up. A window opened 7ms
    /// after its app launched read as unavailable 300ms later, and with no later event naming it, it stayed
    /// out of the switcher until the next summon. So the event-driven acquisition is asked again, a bounded
    /// number of times, for as long as the WindowServer lists the wid (`applyDiscoveredChain` stops there).
    private static func retryAcquisition(_ wid: CGWindowID) {
        let attempt = (acquisitionRetries[wid] ?? 0) + 1
        guard attempt <= acquisitionRetryLimit else {
            acquisitionRetries[wid] = nil
            return
        }
        acquisitionRetries[wid] = attempt
        DispatchQueue.main.asyncAfter(deadline: .now() + acquisitionRetryDelay * Double(attempt)) { discoverWindow(wid) }
    }

    /// Light per-window AX read for already-tracked windows: the facts the WindowServer genuinely cannot
    /// deliver — title (no WS title-change event), the main-window flag and the title bar's buttons. Minimized is not
    /// among them: it is `WsWindowState.minimizedTag`, read from the WS query.
    /// One read per window may run while the scheduler retains only the latest pending request, so
    /// backpressure follows the actual AX cost instead of a guessed delay. Discovery has its own key
    /// (`addDiscoveredWindow`).
    ///
    /// An app with a live `AXTitleChanged` subscription has already pushed the title (`applyObservedTitle`), so the
    /// call is skipped for its windows unless `evenIfPushed`: order-in and order-out fire on every minimize, every Space
    /// move and every raise. A window whose AX title is empty gets no push to ride on, so it is read every time.
    static func refreshWindowTitle(_ window: Window, evenIfPushed: Bool = false) {
        guard let axWindow = window.axUiElement, evenIfPushed || !titleIsPushed(window) else { return }
        let wid = window.cgWindowId, app = window.application
        AxCallScheduler.shared.schedule(key: "wid-\(wid)-generic", context: app.debugId, pid: app.pid, scan: true) { [weak app] in
            guard let app else { return }
            let keys = [kAXTitleAttribute, kAXSubroleAttribute, kAXRoleAttribute, kAXMainAttribute] + titleBarButtonKeys
            let a: AxAttributes
            do {
                a = try axWindow.attributes(keys, pid: app.pid)
            } catch AxError.noAnswer {
                // The element itself could not be messaged — the app answered nothing about a window it is
                // supposed to own. That is the only cheap symptom a CORPSE has, and `reviewExistingWindows` is
                // where it is caught. It is not a verdict: `confirmClosedAfterNoAnswer` re-asks liveness and then asks
                // the app for the wid, and removes only on a real `.absent`. `.appUnresponsive` deliberately keeps
                // propagating so the scheduler retries with backoff instead.
                DispatchQueue.main.async {
                    guard let window = Windows.byWindowId[wid] else { return }
                    WindowCloseConfirmation.confirmClosedAfterNoAnswer(window)
                }
                return
            }
            let title = Window.axOrLiveWindowServerTitle(a.title, wid)
            // Here and not on main: a missing button costs a round trip to the app.
            let buttons = titleBarButtons(a, axWindow, app.pid)
            DispatchQueue.main.async {
                guard let window = Windows.byWindowId[wid] else { return }
                let newTitle = window.bestEffortTitle(title)
                let semantic = SemanticSurface(title: newTitle, subrole: a.subrole, role: a.role, isMain: a.isMain,
                    titleBarButtons: buttons)
                guard Windows.reevaluateAdmission(window, semantic) else { return }
                window.axTitleIsEmpty = a.title?.isEmpty ?? true
                setTitle(newTitle, of: window)
            }
        }
    }

    private static func titleIsPushed(_ window: Window) -> Bool {
        AxTitleNotificationPolicy.pushCoversTitle(
            appDeliversTitles: AxObserverRegistry.deliversTitles(window.application.pid), axTitleIsEmpty: window.axTitleIsEmpty)
    }

    private static func setTitle(_ title: String, of window: Window) {
        guard window.title != title else { return }
        window.title = title
        TrackedWindowStateBridge.dispatch(.titleChanged(wid: window.cgWindowId))
    }

    /// A title an app PUSHED through its own AX observer (`AxObserverRegistry.refreshTitle`), applied on the same path
    /// a read would take. Throttled separately because its rate is chosen by the observed app, not by Glazier's own
    /// reads.
    static func applyObservedTitle(wid: CGWindowID, title: String?, axTitleIsEmpty: Bool) {
        titleThrottler.throttleOrProceed(key: "\(wid)-title") {
            guard let window = Windows.byWindowId[wid] else { return }
            window.axTitleIsEmpty = axTitleIsEmpty
            setTitle(window.bestEffortTitle(title), of: window)
        }
    }

    /// When `reviewExistingWindows` last read each window whose title its app pushes, as a count of reviews.
    private static var lastReviewed = [CGWindowID: UInt64]()
    private static var reviews: UInt64 = 0
    /// Enough to go round 40 windows in 8 showings of the switcher.
    private static let pushedTitlesPerReview = 5

    /// Re-read the AX-only facts WindowServer can't deliver, in case events were incomplete, and find the windows that
    /// closed without a sign. Every window whose title is not pushed, and of the others the few read longest ago: a push
    /// can be missed while an observer is being rebuilt.
    static func reviewExistingWindows() {
        reviews += 1
        lastReviewed = lastReviewed.filter { Windows.byWindowId[$0.key] != nil }
        let pushed = Windows.list.filter { $0.axUiElement != nil && titleIsPushed($0) }
            .sorted { (lastReviewed[$0.cgWindowId] ?? 0, $0.cgWindowId) < (lastReviewed[$1.cgWindowId] ?? 0, $1.cgWindowId) }
        for window in pushed.prefix(pushedTitlesPerReview) {
            lastReviewed[window.cgWindowId] = reviews
            refreshWindowTitle(window, evenIfPushed: true)
        }
        Windows.list.forEach { refreshWindowTitle($0) }
    }

    static func addRunningApplications(_ runningApps: [NSRunningApplication]) {
        runningApps.forEach { runningApp in
            let bundleIdentifier = runningApp.bundleIdentifier
            guard let processIdentifier = ApplicationPidResolver.resolve(
                discoveredPid: nil, reportedPid: runningApp.processIdentifier) else { return }
            if DockEvents.isDock(runningApp) {
                DockEvents.observe(processIdentifier)
            }
            // classify off-main (process & sysctl IPC), then create on main if it's a real app.
            // findOrCreate stays synchronous for the rarer AX-event new-pid path (it re-checks the list).
            // `thenMain`, so the verdict is recorded on the thread that owns the table.
            ProcessCallScheduler.isActualApplication(processIdentifier, bundleIdentifier) { isActual in
                guard isActual else {
                    refusedByDiscovery[processIdentifier] = RefusedApplication(bundleId: bundleIdentifier)
                    return
                }
                refusedByDiscovery[processIdentifier] = nil
                createActualApp(runningApp, processIdentifier)
            }
        }
    }

    // The post-classification half of findOrCreate, for the discovery path where classification already
    // ran off-main via ProcessCallScheduler. Runs on main; dedups by pid so it can't race a parallel creation.
    // Liveness is asked again (local syscalls, no IPC): a process that exits during classification has had
    // its removal processed already, and a dead pid classifies as an application.
    private static func createActualApp(_ runningApp: NSRunningApplication, _ pid: pid_t) {
        guard pid.isAlive(), !pid.isZombie(), !(list.contains { $0.pid == pid }) else { return }
        list.append(Application(runningApp, pid: pid))
    }

    static func removeRunningApplications(_ terminatingApps: [NSRunningApplication]) {
        // A refused process is never in `list`, so the early return below would skip its per-pid verdicts.
        for pid in terminatingApps.map(\.processIdentifier) where pid > 0 {
            refusedByDiscovery[pid] = nil
            ApplicationDiscriminator.forgetProcess(pid)
        }
        let existingAppsToRemove = list.filter { app in terminatingApps.contains { tApp in app.runningApplication.isEqual(tApp) } }
        let existingWindowsToRemove = Windows.list.filter { window in terminatingApps.contains { tApp in window.application.runningApplication.isEqual(tApp) } }
        if existingAppsToRemove.isEmpty && existingWindowsToRemove.isEmpty { return }
        let pidsToRemove = Set(existingAppsToRemove.map(\.pid) + existingWindowsToRemove.map { $0.application.pid })
        for tApp in terminatingApps {
            let ofQuitApp = Windows.list.filter { $0.application.runningApplication.isEqual(tApp) }
            if !ofQuitApp.isEmpty { Logger.debug { "remove appQuit count=\(ofQuitApp.count) \(ofQuitApp.map { $0.debugId })" } }
            Windows.removeWindows(ofQuitApp)
            // processIdentifier may already be -1; identity comparison keeps the tracked pid available for cleanup
            list.removeAll { $0.runningApplication.isEqual(tApp) }
        }
        for pid in pidsToRemove {
            WindowSurfaceInventory.remove(pid: pid)
            AxObserverRegistry.shared.processExited(pid, generation: AttentionEngine.generation(of: pid))
            AttentionEngine.processExited(pid)
            AxCallScheduler.shared.removeEntries(withPrefix: "pid-\(pid)-")
            AxCallScheduler.shared.processExited(pid)
            Windows.forgetAppWindowSetVersion(pid)
            refusedByDiscovery[pid] = nil
            ApplicationDiscriminator.forgetProcess(pid)
            forgetAcquisitionFailures(pid: pid)
            pendingAxCreations = pendingAxCreations.filter { $0.value.pid != pid }
            WindowCloseConfirmation.forget(pid: pid)
            Windows.forgetSurfaceRetirements(pid)
        }
        TrackingHooks.windowsChanged([])
    }

    /// Reads each running app's unread count off its Dock icon, at most once a second. `TrackingHooks.windowsChanged`
    /// is called when one has changed.
    static func refreshBadgesAsync() {
        dockBadgeThrottler.throttleOrProceed {
            let dockPid = DockEvents.dockPid
            AxCallScheduler.shared.schedule(key: "badges", context: "badges", pid: dockPid) {
                guard let dockPid, let axListChildren = try DockEvents.currentList(dockPid)?.attributes([kAXChildrenAttribute]).children else { return }
                // `try?` per item, deliberately: one Dock tile that fails to answer skips itself rather than
                // aborting the whole badge refresh.
                let axAppDockItemUrlAndLabel: [(URL?, String?)] = axListChildren.compactMap {
                    guard let a = try? $0.attributes([kAXSubroleAttribute, kAXIsApplicationRunningAttribute, kAXURLAttribute, kAXStatusLabelAttribute]),
                          a.subrole == kAXApplicationDockItemSubrole, a.appIsRunning ?? false else { return nil }
                    return (a.url, a.statusLabel)
                }
                guard !axAppDockItemUrlAndLabel.isEmpty else { return }
                DispatchQueue.main.async { refreshBadges(axAppDockItemUrlAndLabel) }
            }
        }
    }

    private static func refreshBadges(_ items: [(URL?, String?)]) {
        var changed = false
        for app in list {
            let label = app.activationPolicy == .regular
                ? items.first(where: { $0.0 == app.bundleURL }).flatMap { $0.1 } : nil
            if label != app.dockLabel { changed = true }
            app.dockLabel = label
        }
        if changed { TrackingHooks.windowsChanged([]) }
    }

    static func knownPid(_ runningApp: NSRunningApplication) -> pid_t? {
        let trackedPid = list.first { $0.runningApplication.isEqual(runningApp) }?.pid
        return ApplicationPidResolver.resolve(discoveredPid: trackedPid, reportedPid: runningApp.processIdentifier)
    }

    @discardableResult
    static func findOrCreate(_ pid: pid_t, evidence: AdmissionEvidence = .discovery) -> Application? {
        if let app = (list.first { $0.pid == pid }) { return app }
        // A WindowServer row can name pid 0 (no owner). Asking LaunchServices about it fails 1,078 times a
        // pass and can never do anything else.
        guard pid > 0 else { return nil }
        guard let runningApp = NSRunningApplication(processIdentifier: pid) else {
            Logger.debug { "NSRunningApplication init failed for pid:\(pid)" }
            return nil
        }
        // Asked with the bundle id in hand, so a reused pid misses and is classified properly. The lookup
        // above is a LaunchServices read AppKit already caches; what the refusal saves is the sysctl calls below.
        guard !ApplicationVerdictCache.refusalStillAnswers(refusedByDiscovery[pid],
                  bundleId: runningApp.bundleIdentifier, evidence: evidence) else { return nil }
        guard ApplicationDiscriminator.isActualApplication(pid, runningApp.bundleIdentifier, evidence: evidence) else {
            if evidence == .discovery {
                refusedByDiscovery[pid] = RefusedApplication(bundleId: runningApp.bundleIdentifier)
            }
            return nil
        }
        refusedByDiscovery[pid] = nil
        let app = Application(runningApp, pid: pid)
        list.append(app)
        return app
    }
}
