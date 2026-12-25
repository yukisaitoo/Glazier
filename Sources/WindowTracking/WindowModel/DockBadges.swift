import Cocoa

/// The red badges the Dock shows on the icons of running apps.
enum DockBadges {
    // ≤1 Dock-badge fetch per second
    static let throttler = Throttler(delayInMs: 1000)

    /// Reads each running app's unread count off its Dock icon, at most once a second. `TrackingHooks.windowsChanged`
    /// is called when one has changed.
    static func refresh() {
        throttler.throttleOrProceed {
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
                DispatchQueue.main.async { apply(axAppDockItemUrlAndLabel) }
            }
        }
    }

    private static func apply(_ items: [(URL?, String?)]) {
        var changed = false
        for app in Applications.list {
            let label = app.activationPolicy == .regular
                ? items.first(where: { $0.0 == app.bundleURL }).flatMap { $0.1 } : nil
            if label != app.dockLabel { changed = true }
            app.dockLabel = label
        }
        if changed { TrackingHooks.windowsChanged([]) }
    }
}
