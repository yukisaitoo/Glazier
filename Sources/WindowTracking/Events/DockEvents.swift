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

    /// Subscribes again when the Dock's current list isn't the subscribed one: the Dock rebuilds it (display or
    /// Dock-setting changes, wake), and the old one goes silent without an error.
    static func checkHoverSubscription() {
        guard let dockPid else { return }
        let subscribed = list
        AxCallScheduler.shared.schedule(key: "dock-hover-check", context: "dock", pid: dockPid) {
            let current = try? currentList(dockPid)
            if let current, let subscribed, CFEqual(current, subscribed) { return }
            DispatchQueue.main.async { subscribeHover() }
        }
    }

    /// Off main. Dock → first `AXList` child (the icons; other children are the Dock's own surfaces).
    static func currentList(_ dockPid: pid_t) throws -> AXUIElement? {
        try AXUIElementCreateApplication(dockPid).attributes([kAXChildrenAttribute]).children?
            .first { (try? $0.attributes([kAXRoleAttribute]))?.role == kAXListRole }
    }

    private static let handleEvent: AXObserverCallback = { _, _, notificationName, _ in
        guard notificationName as String == kAXSelectedChildrenChangedNotification else { return }
        DispatchQueue.main.async { TrackingHooks.dockHoverChanged() }
    }
}
