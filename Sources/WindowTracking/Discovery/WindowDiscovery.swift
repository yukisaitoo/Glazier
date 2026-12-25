import Cocoa

/// How a window comes to be known: the sweep over every surface, the search for one that an event names, and the
/// Accessibility element that says what it is. See docs/window-tracking/discovery.md.
enum WindowDiscovery {
    // Discovery, attribute reads and WindowServer state deliberately have no clock throttle. Measured over
    // 12 lifecycle/Space/tab/volume scenarios, a shared 200ms gate suppressed only 3 of 50 requests,
    // delayed 12 by 203-210ms, and guarded model writes costing 0.21ms mean / 0.84ms max. They are coalesced
    // instead (`AxCallScheduler`, `BatchCoalescer`).
    // ≤1 full window-inventory scan per second (on switcher show)
    static let fullRescanThrottler = Throttler(delayInMs: 1000)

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
    /// (`AxObserverRegistry.roundEnded`).
    static func forgetAcquisitionFailures(pid: pid_t) {
        failedAcquisitions = failedAcquisitions.filter { $0.value.pid != pid }
    }

    /// The process ended: drop what is remembered of its windows.
    static func processExited(_ pid: pid_t) {
        forgetAcquisitionFailures(pid: pid)
        pendingAxCreations = pendingAxCreations.filter { $0.value.pid != pid }
    }

    /// The four correction passes, fired together behind the fixed throttle.
    static func manuallyRefreshAllWindows() {
        fullRescanThrottler.throttleOrProceed {
            SpaceSync.run()
            refreshWindowsViaWindowServer()
            WindowReads.reviewExistingWindows()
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

    /// Window discovery inventories every WindowServer surface, then acquires AX semantics only for plausible
    /// parentless destinations. A background tab is on no Space, so no sweep lists it, and one the user has not gone to
    /// yet stays unknown.
    static func refreshWindowsViaWindowServer() {
        // the all-Space wid list comes from ONE CGSCopyWindowsWithOptionsAndTags call over every Space
        // (verified to match the per-Space fan-out), not a second windowToSpacesMap rebuild — `SpaceSync`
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
                    guard let app = Applications.findOrCreate(raw.pid) else { continue }
                    // tracked windows AX has described stay fresh via the WS event stream
                    // (geometry/min/fullscreen) + `WindowReads` (title); discovery only ACQUIRES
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
                scheduleSurfaceAcquisitions(acquisitionRequests)
                // Bound the failure table by the same enumeration that gates everything else here: a wid the
                // WindowServer no longer lists can never be swept again, so its record is dead weight.
                failedAcquisitions = failedAcquisitions.filter { allWids.contains($0.key) }
                acquisitionRetries = acquisitionRetries.filter { allWids.contains($0.key) }
                // phantom detection reuses this same all-Space fetch; the per-window verdicts + latches are
                // the reducer's `.cgsWindowListsRead` branch
                TrackingStateBridge.dispatch(.cgsWindowListsRead(visible: visibleWids, all: allWids,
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
            let keys = [kAXTitleAttribute, kAXSubroleAttribute, kAXRoleAttribute, kAXMainAttribute] + WindowReads.titleBarButtonKeys
            let a = try element.attributes(keys, pid: app.pid)
            let semantic = SemanticSurface(title: a.title, subrole: a.subrole, role: a.role, isMain: a.isMain,
                titleBarButtons: WindowReads.titleBarButtons(a, element, app.pid))
            let raw = currentRaw(discoveredRaw)
            let isFullscreen = raw.isFullscreen
            // Both from the SAME WindowServer snapshot this discovery already holds. Minimized is the WS
            // minimized tag, not an AX read, so a busy app cannot delay it; the tag is distinct from the
            // ordered-out bit, which is also cleared for closing, app-hidden and other-Space windows.
            let isMinimized = raw.isMinimized
            // Resolve the window's REAL Space(s) now, off-main. Window.init defaults spaceIds to the current
            // Space (it runs on main and must avoid this blocking CGS call); for an other-Space window
            // that default is wrong, and the first post-show `SpaceSync` would then correct it → a visible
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
                TrackingStateBridge.dispatch(.discoveryLanded(wid: wid, accepted: window != nil,
                    newlyTracked: newlyTracked, spaceMembership: spaceMembership, isOrderedIn: raw.isVisible))
                // `raw` was read before the Spaces were, and it has just replaced the frame of any event since. It also
                // holds what no other read brings for a window that was open at launch: an alpha of 0.
                if window != nil { WindowReads.updateWindowStatesViaWindowServer([wid]) }
            }
        }
    }

    /// **The surface is judged as it is when accessibility describes it, not as it was when the sweep listed
    /// it.** Chrome keeps its find bar alive while it is closed: ordered out, parentless, and absent from
    /// accessibility, so the sweep keeps asking for it. Reopened, it is a child of its browser window and
    /// accessibility answers for it (`AXWindow` titled "Find in page …") while the row from the sweep still
    /// reads parentless, so judging that row would admit it as a second Chrome window.
    private static func currentRaw(_ raw: WsRawWindow) -> WsRawWindow {
        WindowServerQuery.query([raw.wid]).first ?? raw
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
              let app = Applications.findOrCreate(raw.pid) else { return }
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
}
