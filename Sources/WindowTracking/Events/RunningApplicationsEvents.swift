import Cocoa

class RunningApplicationsEvents {
    private static var appsObserver: NSKeyValueObservation!
    // Many short-lived helper processes (e.g. `*.CompileAppleScript`) launch and quit within ~80ms.
    // Eagerly tracking each is a wasted Application init + deinit, sometimes ~1/sec. We defer tracking
    // a newly-launched app by this delay and skip it if it's already gone, so transient helpers cost nothing.
    // This applies ONLY to apps that appear during continuous monitoring; the initial running-applications
    // pass (`Applications.initialDiscovery`) adds them immediately.
    private static let newAppDebounce = DispatchTimeInterval.milliseconds(250)

    static func observe() {
        // we can't observe NSWorkspace.didLaunchApplicationNotification or NSWorkspace.didTerminateApplicationNotification
        // these only trigger for some apps, mostly GUI app. We need to track all processes as any could spawn a window
        appsObserver = NSWorkspace.shared.observe(\.runningApplications, options: [.old, .new], changeHandler: { (_, change) in handleEvent(change) })
    }

    private static func handleEvent(_ change: NSKeyValueObservedChange<[NSRunningApplication]>) {
        let launched = change.newValue
        let quit = change.oldValue
        if let launched {
            Logger.debug { "launched:\(launched.map { $0.debugId() })" }
            debounceThenAddRunningApplications(launched)
        }
        if let quit {
            Logger.debug { "quit:\(quit.map { $0.debugId() })" }
            Applications.removeRunningApplications(quit)
        }
    }

    /// Defer by `newAppDebounce`, then add only the apps still alive — transient helpers are dropped.
    /// A genuine app that opens a window within the delay is not missed: the window's create event goes through
    /// `WindowDiscovery.discoverWindow`, which calls `findOrCreate` at once, and so does the full inventory
    /// (`WindowDiscovery.manuallyRefreshAllWindows`) on each window's owner pid.
    ///
    /// Liveness is asked of the kernel (`pid_t.isAlive`), not of `isTerminated`: that flag lags the
    /// removal announcement by seconds, and a process admitted after its removal was already processed
    /// is never removed again (`ProcessLivenessTests`).
    private static func debounceThenAddRunningApplications(_ launched: [NSRunningApplication]) {
        DispatchQueue.main.asyncAfter(deadline: .now() + newAppDebounce) {
            let stillAlive = launched.filter { $0.processIdentifier.isAlive() }
            guard !stillAlive.isEmpty else { return }
            Applications.addRunningApplications(stillAlive)
        }
    }
}
