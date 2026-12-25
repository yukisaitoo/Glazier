import Cocoa

/// **One `AXObserver` per live process generation, and nothing per window.** An observer subscribed on the APPLICATION
/// element receives the notifications of every window in it. Its runloop source is removed explicitly when it is
/// released: a source still installed keeps delivering into a generation that no longer exists.
///
/// An AX edge may prompt discovery or reconciliation, but WindowServer evidence still admits and physically retires
/// surfaces. An AX failure must not remove a window, block another process, or delay the first frame.
///
/// Focus answers go to `AttentionEngine.axSemanticFocus`; see docs/window-tracking/focus.md for how they reach the focus
/// order.
///
/// Threading: `apps` belongs to `BackgroundWork.axSemanticsThread` and is only touched there.
/// Callbacks arrive on that thread and hand any IPC to `AxCallScheduler`, so a wedged app stalls its own bounded call
/// and not the runloop every other app's notifications arrive on.
class AxObserverRegistry {
    static let shared = AxObserverRegistry()

    private struct App {
        let process: ProcessGeneration
        let element: AXUIElement
        var observer: AXObserver?
        var subscriptions = AxSubscriptions()
        /// A round of subscribing is under way, or a timer for the next one runs.
        var isAsking = false
    }

    private var apps = [pid_t: App]()
    /// The pids whose observer currently holds a live `titleChanged` subscription. `apps` belongs to the
    /// AX thread, but the decision "may this window's title read be skipped" is taken on main, on the event
    /// path, so the one bit main needs is mirrored here. An app missing from it is simply read the old way,
    /// which is why losing an entry can never lose a title.
    private static let titleCapablePids = Locked<[pid_t: Bool]>([:])
    /// `AxSubscriptions.hasAnswered`, mirrored for the same reason.
    private static let answeredPids = Locked<Set<pid_t>>([])

    private static let destroyCorrelations = Locked<[pid_t: AxDestroyCorrelation]>([:])

    /// **The join `AXUIElementDestroyed` needs.** Its element is dead by callback time, so it cannot be asked
    /// its wid — but `CFEqual` recognises it against the element Glazier cached for the window when it was
    /// discovered, locally, in ~30ns and with no IPC. Mirrored off `Window.axUiElement`, which is main-owned,
    /// because the callback arrives on the AX thread.
    /// An entry going missing costs only the signal: an unmatched destroy is dropped, and removal falls back
    /// to the WindowServer's order-out.
    private static let trackedElements = Locked<[pid_t: [CGWindowID: AXUIElement]]>([:])

    /// Whether this app pushes its title changes, so a title-only AX read for one of its windows is work
    /// the notification has already done (`WindowReads.refreshWindowTitle`).
    static func deliversTitles(_ pid: pid_t) -> Bool {
        titleCapablePids.withLock { $0[pid] != nil }
    }

    static func shouldProbeAfterOrderOut(pid: pid_t, wid: CGWindowID, at: TimeInterval) -> Bool {
        destroyCorrelations.withLock { map in
            var correlation = map[pid] ?? AxDestroyCorrelation()
            let verdict = correlation.shouldProbe(wid, at: at)
            map[pid] = correlation
            return verdict
        }
    }

    private static func noteDestroy(pid: pid_t, wid: CGWindowID, at: TimeInterval) {
        destroyCorrelations.withLock { map in
            var correlation = map[pid] ?? AxDestroyCorrelation()
            correlation.note(wid, at: at)
            map[pid] = correlation
        }
    }

    /// Called from main whenever a window's cached element is set or replaced (`Window.init`,
    /// `Window.rebindAxElement`), and with `nil` when the window leaves the model.
    static func noteTrackedElement(pid: pid_t, wid: CGWindowID, element: AXUIElement?) {
        trackedElements.withLock { map in
            if let element {
                map[pid, default: [:]][wid] = element
            } else {
                map[pid]?.removeValue(forKey: wid)
                if map[pid]?.isEmpty == true { map[pid] = nil }
            }
        }
    }

    private static func forgetTrackedElements(pid: pid_t) {
        trackedElements.withLock { $0[pid] = nil }
        nonWindowElements.withLock { $0[pid] = nil }
    }

    /// Elements that answered a non-window role to a title notification, per pid, so the next delivery from
    /// the same element costs nothing. The subscription is on the application element, and a web page with a
    /// live timer retitles one `AXStaticText` several times a second: measured 88 of 100 deliveries from a
    /// single element over 45s of one idle Chrome window, each paying two round trips to learn it was not
    /// the window. A descendant never becomes a window (an `AXUIElementID` is not reused within a process),
    /// so the verdict holds for the process's life; dropped with `forgetTrackedElements`.
    ///
    /// Bounded and FIFO, so a page that re-creates its nodes cannot grow it without limit: it keeps the 32 most
    /// recently learned descendants, and an evicted one is learned again with one read.
    private static let nonWindowElements = Locked<[pid_t: [AXUIElement]]>([:])
    private static let nonWindowElementsCapacity = 32

    private static func isKnownNonWindow(_ element: AXUIElement, pid: pid_t) -> Bool {
        nonWindowElements.withLock { $0[pid]?.contains { CFEqual($0, element) } ?? false }
    }

    private static func noteNonWindow(_ element: AXUIElement, pid: pid_t) {
        nonWindowElements.withLock { map in
            var elements = map[pid] ?? []
            elements.append(element)
            if elements.count > nonWindowElementsCapacity { elements.removeFirst() }
            map[pid] = elements
        }
    }

    /// Which tracked window this dead element was. A linear `CFEqual` scan over one app's windows: no IPC, so
    /// a delivery naming a sub-element (the common case, and the whole of Finder's 16-in-a-millisecond
    /// bursts) costs a few hundred nanoseconds and stops here.
    private static func trackedWid(of element: AXUIElement, pid: pid_t) -> CGWindowID? {
        trackedElements.withLock { map in
            map[pid]?.first { CFEqual($0.value, element) }?.key
        }
    }

    /// Does this window already have a cached element? The mirror is written on every transition of
    /// `Window.axUiElement` (init, rebind, removal), so an entry means yes. ADVISORY ONLY: it is read off
    /// main, where the model may have moved on, and `WindowDiscovery.applyObservedElement` re-checks the real
    /// thing. Being behind costs one main hop that gets rejected there; being ahead costs nothing, since a
    /// window the model no longer holds is one that hop would have rejected anyway.
    private static func hasTrackedElement(pid: pid_t, wid: CGWindowID) -> Bool {
        trackedElements.withLock { $0[pid]?[wid] != nil }
    }

    /// Counts the focused-window and main-window notifications of every app, on the observer thread.
    private var focusNotifications: UInt64 = 0
    /// Per process, the place in that count of the last notification whose window was published.
    private var publishedFocusOrder = [pid_t: UInt64]()

    /// Glazier's own process is excluded: a same-process AX read runs AppKit on the CALLING thread, and this
    /// provider's whole point is to do that work off-main. `AXUIElement.onCorrectThread` exists for the reads
    /// we cannot avoid; an observer we can simply not create.
    func processStarted(_ pid: pid_t) {
        guard pid != AXUIElement.currentProcessPid else { return }
        let process = ProcessGeneration(pid: pid, generation: AttentionEngine.generation(of: pid))
        onAxThread { self.register(process) }
    }

    /// **Generation-checked.** Called both from the explicit quit path and from `Application.deinit`, and a
    /// deinit can land AFTER a replacement process has already registered under the reused pid. Tearing down
    /// by pid alone would then kill the live observer of the new process.
    func processExited(_ pid: pid_t, generation: UInt64) {
        onAxThread {
            guard self.apps[pid]?.process.generation == generation else { return }
            self.teardown(pid)
        }
    }

    /// The user came to this app, so it is alive: worth asking again for what it has not granted. It does nothing while
    /// nothing is owed or a timer runs.
    func recover(_ pid: pid_t) {
        onAxThread { self.apps[pid].map { self.askForWhatIsOwed($0.process) } }
    }

    /// Every process at once, after a wake or an unlock.
    func recoverAll() {
        onAxThread { self.apps.values.forEach { self.askForWhatIsOwed($0.process) } }
    }

    // MARK: registration

    private func register(_ process: ProcessGeneration) {
        guard apps[process.pid]?.process != process else { return }
        teardown(process.pid)
        apps[process.pid] = App(process: process, element: AXUIElementCreateApplication(process.pid))
        askForWhatIsOwed(process)
    }

    /// One round: everything owed, in one block. It ends at the first call the app is too busy for, since each further
    /// one would hold the worker for another second.
    private func askForWhatIsOwed(_ process: ProcessGeneration) {
        guard let app = apps[process.pid], app.process == process, !app.isAsking, !app.subscriptions.owed.isEmpty else { return }
        apps[process.pid]?.isAsking = true
        guard let observer = app.observer ?? createObserver(process) else { return roundEnded(process, nil, [:]) }
        let owed = AxNotificationCapability.allCases.filter(app.subscriptions.owed.contains)
        let refcon = UnsafeMutableRawPointer(bitPattern: UInt(process.pid))
        AxCallScheduler.shared.schedule(key: "axobs-\(process.pid)-subscribe", context: "axSemantics", pid: process.pid) {
            var answers = [AxNotificationCapability: AxSubscriptions.Answer]()
            var isBusy = false
            for capability in owed where !isBusy {
                let result = app.element.addNotification(observer, capability.notificationName, refcon)
                answers[capability] = Self.answer(from: result)
                isBusy = result == .cannotComplete
                if answers[capability] != .subscribed {
                    Logger.debug { "axobs pid=\(process.pid) \(capability.logName) refused \(result.rawValue)" }
                }
            }
            self.onAxThread { [answers] in self.roundEnded(process, observer, answers) }
            // The scheduler hears what the result says of the app. The retry is `AxSubscriptions`'s.
            if isBusy { throw AxError.appUnresponsiveDoNotRetry }
            if !answers.values.contains(.subscribed) { throw AxError.noAnswer }
        }
    }

    /// The observer is checked, never force-unwrapped: `AXObserverCreate` does return nil, for a process
    /// that is already gone.
    ///
    /// **`.commonModes`, and added once per fresh observer.** A source added in the default mode alone stops delivering
    /// while a scroll or a menu tracking loop is up.
    private func createObserver(_ process: ProcessGeneration) -> AXObserver? {
        var created: AXObserver?
        guard AXObserverCreate(process.pid, Self.callback, &created) == .success, let observer = created,
              let runLoop = BackgroundWork.axSemanticsThread?.runLoop else { return nil }
        CFRunLoopAddSource(runLoop, AXObserverGetRunLoopSource(observer), .commonModes)
        apps[process.pid]?.observer = observer
        return observer
    }

    private func roundEnded(_ process: ProcessGeneration, _ observer: AXObserver?,
                            _ answers: [AxNotificationCapability: AxSubscriptions.Answer]) {
        // The process may have died, or been replaced by a new generation, while the round was out.
        guard var app = apps[process.pid], app.process == process, app.observer === observer else { return }
        let hadAnswered = app.subscriptions.hasAnswered
        let next = app.subscriptions.roundEnded(answers)
        app.isAsking = false
        apps[process.pid] = app
        publish(app)
        // **Rescan when an app first ANSWERS, not each time we ask it.** That is the moment its windows may be
        // acquirable at last. An app that is silent for good is asked again on every retry, and a whole-machine rescan
        // for each try is what this avoids.
        if !hadAnswered, app.subscriptions.hasAnswered {
            DispatchQueue.main.async {
                // The rescan is owed a fresh surface budget or it cannot act on what this moment just
                // taught it: the inventory sweep's give-up is keyed to the app's window set, so the
                // verdicts it reached while this process was silent would refuse this very pass, and the
                // app's windows would stay untracked for as long as it keeps its window set still.
                WindowDiscovery.forgetAcquisitionFailures(pid: process.pid)
                WindowDiscovery.manuallyRefreshAllWindows()
            }
        }
        switch next {
        case .nothingOwed: break
        case .waitForATrigger(let releasesObserver): if releasesObserver { releaseObserver(process.pid) }
        case let .ask(delay, withNewObserver):
            if withNewObserver { releaseObserver(process.pid) }
            apps[process.pid]?.isAsking = true
            BackgroundWork.axSemanticsThread?.asyncAfter(delay) {
                guard self.apps[process.pid]?.process == process else { return }
                self.apps[process.pid]?.isAsking = false
                self.askForWhatIsOwed(process)
            }
        }
    }

    private func publish(_ app: App) {
        if app.subscriptions.hasAnswered { Self.answeredPids.withLock { _ = $0.insert(app.process.pid) } }
        Self.setTitleCapability(app.process.pid, app.subscriptions.subscribed.contains(.titleChanged))
    }

    // MARK: teardown

    /// **Synchronous invalidation**, runloop source included (see the type doc).
    private func teardown(_ pid: pid_t) {
        guard apps[pid] != nil else { return }
        releaseObserver(pid)
        apps[pid] = nil
        AxCallScheduler.shared.removeEntries(withPrefix: "axobs-\(pid)-")
        publishedFocusOrder[pid] = nil
        Self.answeredPids.withLock { _ = $0.remove(pid) }
        Self.forgetTrackedElements(pid: pid)
        Self.destroyCorrelations.withLock { $0[pid] = nil }
    }

    /// Whether this app has ever answered accessibility, so that silence from it now is a hang and not an app that
    /// never answers.
    static func hasAnswered(_ pid: pid_t) -> Bool { answeredPids.withLock { $0.contains(pid) } }

    private static func setTitleCapability(_ pid: pid_t, _ delivers: Bool) {
        titleCapablePids.withLock { $0[pid] = delivers ? true : nil }
    }

    private func releaseObserver(_ pid: pid_t) {
        Self.setTitleCapability(pid, false)
        guard let observer = apps[pid]?.observer else { return }
        apps[pid]?.observer = nil
        guard let runLoop = BackgroundWork.axSemanticsThread?.runLoop else { return }
        CFRunLoopRemoveSource(runLoop, AXObserverGetRunLoopSource(observer), .commonModes)
    }

    // MARK: callbacks

    /// The process travels in the refcon rather than being asked for over IPC on every delivery.
    private static let callback: AXObserverCallback = { observer, element, notification, refcon in
        guard let refcon, let capability = AxNotificationCapability(notificationName: notification as String) else { return }
        shared.handle(pid_t(UInt(bitPattern: refcon)), observer, capability, element)
    }

    /// Runs on the observer thread. It makes no AX call itself: each edge's reads go to `AxCallScheduler`, so a
    /// wedged app cannot hold this runloop. What each edge reads is on `refreshTitle`, `windowCreated` and
    /// `resolveWid`.
    private func handle(_ pid: pid_t, _ observer: AXObserver, _ capability: AxNotificationCapability,
                        _ element: AXUIElement) {
        guard let app = apps[pid], app.observer === observer else { return }
        guard capability != .titleChanged else { return refreshTitle(app.process, element) }
        guard capability != .elementDestroyed else { return windowDestroyed(app.process, element) }
        guard capability != .windowCreated else { return windowCreated(app.process, element) }
        focusNotifications += 1
        resolveWid(app.process, element, capability: capability, order: focusNotifications)
    }

    /// **The title, straight from the app that changed it.** Only a window's own element speaks for the window
    /// (`AxTitleNotificationPolicy`).
    ///
    /// Every read goes through `withoutRetry`: a retry would re-ask a question that has moved on, and
    /// `WindowReads.reviewExistingWindows` re-reads the title for anything this missed. The per-key hold in
    /// `AxCallScheduler` plus the per-wid throttle on the apply side bound an app that renames its window
    /// continuously.
    ///
    /// Two local `CFEqual` scans run before any IPC, on the observer thread. An element cached as a window's root
    /// (`trackedElements`) IS the window, so only the title is read. One already seen to be a descendant
    /// (`nonWindowElements`) is dropped outright. Anything else pays one read for role and title together, and the wid
    /// only once the role says window, so a descendant's first delivery costs one round trip and its later ones none.
    private func refreshTitle(_ process: ProcessGeneration, _ element: AXUIElement) {
        let trackedWid = Self.trackedWid(of: element, pid: process.pid)
        guard trackedWid != nil || !Self.isKnownNonWindow(element, pid: process.pid) else { return }
        AxCallScheduler.shared.schedule(key: Self.perElementKey("axobs-title", process.pid, element),
                                        context: "axSemantics", pid: process.pid) {
            if let wid = trackedWid {
                let axTitle = try Self.withoutRetry { try element.attributes([kAXTitleAttribute], pid: process.pid).title }
                if let axTitle { Self.pushTitle(wid: wid, axTitle: axTitle) }
                return
            }
            let attributes = try Self.withoutRetry {
                try element.attributes([kAXTitleAttribute, kAXRoleAttribute], pid: process.pid)
            }
            switch AxTitleNotificationPolicy.verdict(role: attributes.role, title: attributes.title) {
                case .ignoreNotTheWindow:
                    // An app can leave the role out of an answer. Remembered as no window, a real one would never
                    // have its title changes read again.
                    if attributes.role != nil { Self.noteNonWindow(element, pid: process.pid) }
                    Logger.debug { "axTitle pid=\(process.pid) named role=\(attributes.role ?? "nil"); ignored" }
                case .ignoreNoTitle: break
                case .apply(let axTitle):
                    let wid = try Self.withoutRetry { try element.cgWindowId(pid: process.pid) }
                    guard wid != 0 else { return }
                    Self.offerElement(process, wid, element, source: "axTitle")
                    Self.pushTitle(wid: wid, axTitle: axTitle)
            }
        }
    }

    private static func withoutRetry<Answer>(_ read: () throws -> Answer) throws -> Answer {
        do { return try read() } catch AxError.appUnresponsive { throw AxError.appUnresponsiveDoNotRetry }
    }

    private static func pushTitle(wid: CGWindowID, axTitle: String) {
        let title = Window.axOrLiveWindowServerTitle(axTitle, wid)
        DispatchQueue.main.async {
            WindowReads.applyObservedTitle(wid: wid, title: title, axTitleIsEmpty: axTitle.isEmpty)
        }
    }

    /// **The app says one window element ended.** Matched locally, then reconciled against a fresh AX window
    /// list and a direct WindowServer surface query. The notification is authoritative only for the node:
    /// apps rebuild one while its window stays on screen (Chromium and Electron do it routinely), and
    /// condemning on that edge alone makes a live window (seen with QQ) vanish and return with no MRU history.
    private func windowDestroyed(_ process: ProcessGeneration, _ element: AXUIElement) {
        guard let wid = Self.trackedWid(of: element, pid: process.pid) else { return }
        Self.noteDestroy(pid: process.pid, wid: wid, at: ProcessInfo.processInfo.systemUptime)
        DispatchQueue.main.async {
            guard let window = Windows.byWindowId[wid], window.application.pid == process.pid else { return }
            Logger.debug { "axDestroy #\(wid) pid=\(process.pid) → reconciling" }
            TrackingStateBridge.dispatch(.axElementEnded(wid: wid))
        }
    }

    /// **The app says a window element now exists.** WindowServer 811 remains the primary physical trigger;
    /// this also prompts idempotent discovery for what 811 does not emit (a retained window shown again, a
    /// background tab selected for the first time) and hands over the live element. For an already-tracked wid it only
    /// refreshes that.
    private func windowCreated(_ process: ProcessGeneration, _ element: AXUIElement) {
        AxCallScheduler.shared.schedule(key: Self.perElementKey("axobs-created", process.pid, element),
                                        context: "axSemantics", pid: process.pid) {
            let wid = try element.cgWindowId(pid: process.pid)
            guard wid != 0 else { return }
            DispatchQueue.main.async {
                WindowDiscovery.applyObservedWindowCreated(wid: wid, pid: process.pid, element: element)
            }
        }
    }

    /// **Every notification arrives holding a live window element, so offer it rather than drop it.** For a window on
    /// another Space this is the only way to its element short of a sweep. The wid was just read off this same
    /// element, so the binding is proven. `WindowDiscovery.applyObservedElement` decides, including the role check that
    /// keeps a descendant out of `Window.axUiElement`. `windowCreated` is not routed through here: it also finds the window.
    ///
    /// The mirror check keeps the ordinary notification off the main queue: almost every window already has an
    /// element.
    private static func offerElement(_ process: ProcessGeneration, _ wid: CGWindowID, _ element: AXUIElement,
                                     source: String) {
        guard wid != 0, !hasTrackedElement(pid: process.pid, wid: wid) else { return }
        DispatchQueue.main.async {
            WindowDiscovery.applyObservedElement(wid: wid, pid: process.pid, element: element, source: source)
        }
    }

    /// **Not cached by element.** Two `AXUIElement`s for one window are different objects that `CFEqual`
    /// considers the same, and their `CFHash` is not unique, so a cache keyed either way can hand back
    /// another window's id. `_AXUIElementGetWindow` is the cheapest AX call there is and a semantic edge is
    /// rare — a focus change, not a stream — so it is read each time, on the bounded pool.
    ///
    /// `order` is the notification's place among the focused-window and main-window ones. Their reads run side by
    /// side, so an answer can land after that of a later notification, and `publishSemantic` drops it then.
    private func resolveWid(_ process: ProcessGeneration, _ element: AXUIElement, capability: AxNotificationCapability,
                            order: UInt64) {
        // **Keyed per capability, not per pid.** `AxCallScheduler` keeps one pending block per key, and
        // focused-window and main-window changes arrive together on almost every switch, so a shared key
        // would let one read swallow the other, which can name another window.
        AxCallScheduler.shared.schedule(key: "axobs-wid-\(process.pid)-\(capability.logName)",
                                        context: "axSemantics", pid: process.pid) {
            let wid = try element.cgWindowId(pid: process.pid)
            Self.offerElement(process, wid, element, source: capability.logName)
            self.onAxThread {
                // The process may have died, or been replaced by a new generation, while the read was out.
                guard self.apps[process.pid]?.process == process else { return }
                self.publishSemantic(process, wid, order: order)
            }
        }
    }

    private func publishSemantic(_ process: ProcessGeneration, _ wid: CGWindowID, order: UInt64) {
        guard wid != 0, order > publishedFocusOrder[process.pid] ?? 0 else { return }
        publishedFocusOrder[process.pid] = order
        DispatchQueue.main.async { AttentionEngine.axSemanticFocus(pid: process.pid, wid: wid) }
    }

    // MARK: plumbing

    private func onAxThread(_ block: @escaping () -> Void) {
        guard let thread = BackgroundWork.axSemanticsThread else { return }
        thread.async(block)
    }

    /// **A scheduler key for a notification whose payload is ONE WINDOW.** `AxCallScheduler` holds a single
    /// pending block per key and overwrites it, so a pid-wide key does not coalesce a burst from one app — it
    /// runs the first delivery and the last and DROPS everything between, each of which named a different
    /// window. Five Finder tabs created in the same millisecond is the ordinary shape of a Cmd+T burst.
    ///
    /// The element POINTER is a discriminator, not an identity (see `resolveWid`). Two pointers for one window
    /// give two keys and run the block twice, which is harmless because every consumer is idempotent; what
    /// must never happen is two WINDOWS sharing a key, and distinct objects cannot.
    private static func perElementKey(_ prefix: String, _ pid: pid_t, _ element: AXUIElement) -> String {
        "\(prefix)-\(pid)-\(UInt(bitPattern: ObjectIdentifier(element)))"
    }

    /// `kAXErrorAPIDisabled` (-25211) is a busy app, not a lost permission: several processes answer it on a
    /// machine with Accessibility granted (measured). Glazier losing its own permission restarts the process
    /// (`PermissionChangePolicy`), so no per-app result is ever treated as global.
    private static func answer(from result: AXError) -> AxSubscriptions.Answer {
        switch result {
        case .success, .notificationAlreadyRegistered: .subscribed
        case .notificationUnsupported, .notImplemented: .unsupported
        case .invalidUIElement, .invalidUIElementObserver: .invalidObserver
        default: .refused
        }
    }
}

extension AxNotificationCapability {
    var notificationName: String {
        switch self {
        case .focusedWindowChanged: return kAXFocusedWindowChangedNotification
        case .mainWindowChanged: return kAXMainWindowChangedNotification
        case .titleChanged: return kAXTitleChangedNotification
        case .windowCreated: return kAXWindowCreatedNotification
        case .elementDestroyed: return kAXUIElementDestroyedNotification
        }
    }

    init?(notificationName: String) {
        guard let match = Self.allCases.first(where: { $0.notificationName == notificationName }) else {
            return nil
        }
        self = match
    }
}
