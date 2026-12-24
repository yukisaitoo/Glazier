import Cocoa

/// The Dock's accessibility notifications: hovers on its icon list, for Dock previews. Also where the Dock's
/// process and its icon list are found, for the unread counts.
class DockEvents {
    private static var axObserver: AXObserver?
    /// Set only for a process that passes `isDock`.
    private(set) static var dockPid: pid_t?
    /// The Dock's icon list, once subscribed for hovers. The Dock can rebuild it; `checkHoverSubscription`
    /// notices. Main thread.
    private(set) static var list: AXUIElement?
    private static var listGeneration = 0
    /// Whether anything wants to hear of hovers. While false the Dock's list is not subscribed to. Main thread.
    static var watchesHover = false {
        didSet { if watchesHover, !oldValue { subscribeHover() } }
    }

    /// Any app can claim the Dock's bundle id; only the real one runs from this SIP-protected path.
    static func isDock(_ app: NSRunningApplication) -> Bool {
        app.bundleIdentifier == "com.apple.dock" && app.bundleURL?.path == "/System/Library/CoreServices/Dock.app"
    }

    static func observe(_ pid: pid_t) {
        dockPid = pid
        list = nil
        // A relaunched Dock gets a new observer; the dead one's source would otherwise stay on the run loop.
        if let old = axObserver {
            CFRunLoopRemoveSource(BackgroundWork.axSemanticsThread.runLoop, AXObserverGetRunLoopSource(old), .commonModes)
        }
        axObserver = nil
        var created: AXObserver?
        // Fails for a process that is already gone, e.g. a Dock that quit again right after launching.
        guard AXObserverCreate(pid, handleEvent, &created) == .success, let observer = created else {
            Logger.error { "Couldn't observe the Dock (pid \(pid))" }
            return
        }
        axObserver = observer
        CFRunLoopAddSource(BackgroundWork.axSemanticsThread.runLoop, AXObserverGetRunLoopSource(observer), .commonModes)
        guard watchesHover else { return }
        subscribeHover()
        // `subscribeHover` just subscribed; only the settle re-check is owed (a relaunched Dock may have no list yet).
        DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) { dockMayHaveRebuiltList() }
    }

    /// The Dock rebuilds its icon list on display and Dock-setting changes and on wake, and the old list goes
    /// silent without an error. Called on each of those and on every app activation: a Dock-setting change
    /// ends with the user leaving System Settings, which activates another app. One off-main AX read of the
    /// Dock per call, so nothing runs while the machine is idle.
    /// See docs/research/dock.md "The Dock's row of icons is rebuilt, and the old one goes silent".
    ///
    /// `settling`: the Dock may still be building its list when the event arrives (a relaunched Dock has none
    /// yet, a wake or display change can rebuild it a beat later), so check once more after `settleDelay`.
    static func dockMayHaveRebuiltList(settling: Bool = false) {
        guard watchesHover else { return }
        checkHoverSubscription()
        guard settling else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) { dockMayHaveRebuiltList() }
    }

    private static let settleDelay = 3.0

    /// Finds the Dock's icon list and subscribes it to hover changes off main, then records it here. A retry
    /// re-adding the notification gets `notificationAlreadyRegistered`, which counts as success.
    static func subscribeHover() {
        guard let dockPid, let axObserver else { return }
        listGeneration += 1
        let generation = listGeneration
        AxCallScheduler.shared.schedule(key: "dock-hover-sub", context: "dock", pid: dockPid) {
            guard let found = try currentList(dockPid),
                  try found.subscribeToNotification(axObserver, kAXSelectedChildrenChangedNotification) else { return }
            DispatchQueue.main.async {
                guard generation == listGeneration else { return }
                list = found
            }
        }
    }

    /// Subscribes again when the Dock's current list isn't the subscribed one.
    static func checkHoverSubscription() {
        guard let dockPid else { return }
        let subscribed = list
        AxCallScheduler.shared.schedule(key: "dock-hover-check", context: "dock", pid: dockPid) {
            var current: AXUIElement?, isBusy = false
            do { current = try currentList(dockPid) } catch AxError.appUnresponsive { isBusy = true } catch {}
            if let current, let subscribed, CFEqual(current, subscribed) { return }
            DispatchQueue.main.async { subscribeHover() }
            // The subscription asks again by itself.
            if isBusy { throw AxError.appUnresponsiveDoNotRetry }
        }
    }

    /// Off main. Dock → first `AXList` child (the icons; other children are the Dock's own surfaces).
    static func currentList(_ dockPid: pid_t) throws -> AXUIElement? {
        try AXUIElementCreateApplication(dockPid).attributes([kAXChildrenAttribute]).children?
            .first { (try? $0.attributes([kAXRoleAttribute]))?.role == kAXListRole }
    }

    /// What a read of the Dock found under the pointer: a running app's icon.
    struct HoveredItem {
        let bundleId: String?
        let url: URL
        /// top-left global, as Accessibility reports it
        let axFrame: CGRect
        let listAxFrame: CGRect
    }

    /// Reads the icon under the pointer off main, and calls back on main with it, or with nil when the pointer
    /// is on no icon of a running app.
    static func readHoveredItem(_ completion: @escaping (HoveredItem?) -> Void) {
        guard let list, let dockPid else { return completion(nil) }
        AxCallScheduler.shared.schedule(key: "dock-hover", context: "dock", pid: dockPid) {
            let item = try readItem(list)
            DispatchQueue.main.async { completion(item) }
        }
    }

    /// Off main: IPC with the Dock.
    private static func readItem(_ list: AXUIElement) throws -> HoveredItem? {
        let listAttributes = try list.attributes([kAXSelectedChildrenAttribute, kAXPositionAttribute, kAXSizeAttribute])
        guard let element = listAttributes.selectedChildren?.first,
              let listPosition = listAttributes.position, let listSize = listAttributes.size else { return nil }
        let a = try element.attributes([kAXSubroleAttribute, kAXIsApplicationRunningAttribute, kAXURLAttribute, kAXPositionAttribute, kAXSizeAttribute])
        guard a.subrole == kAXApplicationDockItemSubrole, a.appIsRunning == true,
              let url = a.url, let position = a.position, let size = a.size else { return nil }
        return HoveredItem(bundleId: Bundle(url: url)?.bundleIdentifier, url: url, axFrame: CGRect(origin: position, size: size),
            listAxFrame: CGRect(origin: listPosition, size: listSize))
    }

    /// The tracked app a Dock icon stands for: by its bundle's path, or failing that by its bundle id.
    static func application(for item: HoveredItem) -> Application? {
        let path = item.url.standardizedFileURL.path
        if let application = Applications.list.first(where: { $0.bundleURL?.standardizedFileURL.path == path }) {
            return application
        }
        guard let bundleId = item.bundleId else { return nil }
        return Applications.list.first { $0.bundleIdentifier == bundleId }
    }

    private static let handleEvent: AXObserverCallback = { _, _, notificationName, _ in
        guard notificationName as String == kAXSelectedChildrenChangedNotification else { return }
        DispatchQueue.main.async { TrackingHooks.dockHoverChanged() }
    }
}
