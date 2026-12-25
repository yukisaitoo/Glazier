import Cocoa

/// What is read again of a window that is known: its state from the window server, its title and buttons from its app.
enum WindowReads {
    // ≤1 model update per window per 200ms for titles an app pushes (`applyObservedTitle`)
    static let titleThrottler = ThrottlerWithKey(delayInMs: 200)

    /// Read with every window description (discovery and the title refresh), so the buttons follow a window
    /// whose title bar changes.
    static let titleBarButtonKeys = [kAXCloseButtonAttribute, kAXMinimizeButtonAttribute,
                                     kAXFullScreenButtonAttribute, kAXFullscreenAttribute]

    /// A window that is itself fullscreen keeps all three: a dialog or panel can't be, and what a hidden title
    /// bar reports has not been measured.
    static func titleBarButtons(_ a: AxAttributes, _ element: AXUIElement, _ pid: pid_t) -> TitleBarButtons {
        guard a.isFullscreen != true else { return .all }
        return .offered(closeButton: a.closeButton != nil, minimizeButton: a.minimizeButton != nil,
            fullScreenButton: a.fullScreenButton != nil,
            minimizeSettable: { element.isSettable(kAXMinimizedAttribute, pid: pid) },
            fullScreenSettable: { element.isSettable(kAXFullscreenAttribute, pid: pid) })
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
                    isFullscreen: raw.isFullscreen, isVisible: raw.isVisible,
                    isMinimized: raw.isMinimized, alpha: raw.alpha))
            }
            DispatchQueue.main.async {
                defer { finish() }
                let fresh = decoded.filter { windowStateReads.accepts($0.0.wid) && Windows.byWindowId[$0.0.wid] != nil }
                guard !fresh.isEmpty else { return }
                Windows.reevaluatePhysicalEvidence(fresh.map { $0.0 })
                TrackingStateBridge.dispatch(.windowServerStateRead(fresh.map { $0.1 }))
            }
        }
    }

    /// Light per-window AX read for already-tracked windows: the facts the WindowServer genuinely cannot
    /// deliver — title (no WS title-change event), the main-window flag and the title bar's buttons. Minimized is not
    /// among them: it is `WsRawWindow.minimizedTag`, read from the WS query.
    /// One read per window may run while the scheduler retains only the latest pending request, so
    /// backpressure follows the actual AX cost instead of a guessed delay. Discovery has its own key
    /// (`WindowDiscovery.addDiscoveredWindow`).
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
        TrackingStateBridge.dispatch(.titleChanged(wid: window.cgWindowId))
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
}
