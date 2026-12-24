import Cocoa

class ScreensEvents {
    private static let screenChangeThrottler = Throttler(delayInMs: 200)

    static func observe() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleEvent), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private static func handleEvent(_ notification: Notification) {
        // screen notifications often arrive in groups (e.g. 2 in a row in a short time)
        screenChangeThrottler.throttleOrProceed {
            Logger.debug { notification.name.rawValue }
            Spaces.refresh()
            Screens.refresh()
            // A display that comes back can have its Space under a new number (`SleepWakeEvents`), and every window
            // on it still holds the old one.
            Applications.syncSpacesState()
            TrackingHooks.windowsChanged(Windows.list, false)
            DockEvents.dockMayHaveRebuiltList(settling: true)
            Logger.info { "screens:\(NSScreen.screens.map { ($0.cachedUuid() ?? "nil" as CFString, $0.frame) })" }
            Logger.info { "currentSpace:\(Spaces.currentSpaceIndex) (id:\(Spaces.currentSpaceId)) spaces:\(Spaces.screenSpacesMap)" }
        }
    }
}
