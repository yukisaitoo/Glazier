import Cocoa

/// The running apps that can have windows.
class Applications {
    static var list = [Application]()
    static var frontmostPid = NSWorkspace.shared.frontmostApplication?.processIdentifier

    /// Pids the discovery path has already refused, and what they were refused as. Read through
    /// `ApplicationVerdictCache.refusalStillAnswers`, which owns both rules (discovery-only, bundle id must
    /// still match) and says why each is load-bearing. Dropped in `removeRunningApplications` when the exiting
    /// process still reports its pid; one reporting -1 keeps its entry until the pid's next owner is classified
    /// with a different bundle id.
    private static var refusedByDiscovery = [pid_t: RefusedApplication]()

    static func initialDiscovery() {
        addRunningApplications(NSWorkspace.shared.runningApplications)
        RunningApplicationsEvents.observe()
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
            WindowDiscovery.processExited(pid)
            WindowCloseConfirmation.forget(pid: pid)
            Windows.forgetSurfaceRetirements(pid)
        }
        TrackingHooks.windowsChanged([])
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
