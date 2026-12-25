#if DEBUG
import AppKit
import DesktopModel
import Input
import PrivateAPI

/// Starts window tracking in this short-lived process, waits for its first inventory, and writes out what it
/// tracks next to what macOS lists, with the verdict of `DesktopComparison`. It moves nothing and shows nothing.
/// It reads other apps through Accessibility, waiting at most a second on each. It also adds the click tap as
/// the app does, to learn whether macOS creates it: that tap listens for one kind of event AppKit posts when a
/// click activates a window, and sees no key and no pointer movement.
@MainActor
enum DesktopModelProbe {
    struct Result: Encodable {
        let started: Bool
        let clickTapCreated: Bool
        let secondsToSettle: Double
        /// How many change notifications arrived while the probe ran, by kind.
        let windowChanges: Int
        let focusChanges: Int
        let lastFocusedWindow: CGWindowID?
        let comparison: DesktopComparison
        let model: [ModelWindow]
        let system: [DesktopComparison.SystemWindow]
    }

    struct ModelWindow: Encodable {
        let id: CGWindowID
        let app: String
        let title: String
        let frame: CGRect?
        let spaces: [UInt64]
        let state: String
        let focusRank: Int
    }

    static func run() async -> Result {
        let clock = ContinuousClock(), began = clock.now
        var windowChanges = 0, focusChanges = 0
        let observation = Desktop.observe { change in
            if change == .focus { focusChanges += 1 } else { windowChanges += 1 }
        }
        defer { Desktop.stopObserving(observation) }
        let started = Desktop.start()
        let taps = EventTapService()
        let clickTap = taps.add(
            "window clicks", at: .cgAnnotatedSessionEventTap, events: Desktop.clickEvents, canSwallow: false
        ) { _, event in
            Desktop.handleClickEvent(event)
            return event
        }
        defer { clickTap.map(taps.remove) }
        if started {
            await settleAndRescan()
        }
        let waited = clock.now - began
        let windows = Desktop.windows, system = systemWindows()
        return Result(
            started: started, clickTapCreated: clickTap != nil,
            secondsToSettle: Double(waited.components.seconds) + Double(waited.components.attoseconds) / 1e18,
            windowChanges: windowChanges, focusChanges: focusChanges, lastFocusedWindow: Desktop.lastFocusedWindow()?.id,
            comparison: DesktopComparison(
                model: windows, system: system, modelSpaces: Desktop.spaces, systemSpaces: systemSpaces(),
                ownProcess: ProcessInfo.processInfo.processIdentifier),
            model: windows.sorted { $0.focusRank < $1.focusRank }.map(describe), system: system)
    }

    /// Waits for the first inventory, windows on other Spaces included. Done when two seconds have gone by, no
    /// discovery is under way, and two looks a quarter of a second apart find the same windows. Gives up after eight
    /// seconds.
    static func settle() async {
        var previous: [DesktopWindow]?
        for look in 1...32 {
            try? await Task.sleep(for: .milliseconds(250))
            let now = Desktop.windows
            if look >= 8, !Desktop.isDiscovering, !now.isEmpty, now == previous { return }
            previous = now
        }
    }

    /// `settle`, then a second inventory, as a feature would ask for one before it shows windows: it finds the tabs
    /// that the first look at their window came too early for.
    static func settleAndRescan() async {
        await settle()
        Desktop.rescan()
        try? await Task.sleep(for: .milliseconds(1500))
    }

    private static func describe(_ window: DesktopWindow) -> ModelWindow {
        let states = [
            window.isMinimized ? "minimised" : nil, window.isFullscreen ? "full screen" : nil,
            window.isOfHiddenApp ? "app hidden" : nil
        ]
        return ModelWindow(
            id: window.id, app: window.bundleIdentifier ?? "process \(window.processID)", title: window.title, frame: window.frame,
            spaces: window.spaceIDs, state: states.compactMap { $0 }.joined(separator: ", "), focusRank: window.focusRank)
    }

    static func systemWindows() -> [DesktopComparison.SystemWindow] {
        let listed = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        var regularApps = [pid_t: Bool]()
        let parents = parentIDs(of: listed.compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        return listed.compactMap { window in
            guard let id = window[kCGWindowNumber as String] as? CGWindowID, let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                let frame = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }),
                // The window manager has surfaces with no frame, and JSON has no word for that.
                !frame.isNull
            else { return nil }
            let isRegular = regularApps[pid] ?? (NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular)
            regularApps[pid] = isRegular
            return DesktopComparison.SystemWindow(
                id: id, processID: pid, owner: window[kCGWindowOwnerName as String] as? String ?? "",
                title: window[kCGWindowName as String] as? String ?? "", frame: frame,
                layer: window[kCGWindowLayer as String] as? Int ?? 0, alpha: window[kCGWindowAlpha as String] as? Double ?? 1,
                isOnScreen: window[kCGWindowIsOnscreen as String] as? Bool ?? false, isOfRegularApp: isRegular, parentID: parents[id] ?? 0)
        }
    }

    /// The public window list does not say which window another is attached to.
    private static func parentIDs(of windows: [CGWindowID]) -> [CGWindowID: CGWindowID] {
        guard WindowTrackingCallsAreAvailable(), SpaceCallsAreAvailable() else { return [:] }
        let rows = SLSWindowQueryResultCopyWindows(SLSWindowQueryWindows(CGSMainConnectionID(), windows as CFArray, 0))
        var parents = [CGWindowID: CGWindowID]()
        while SLSWindowIteratorAdvance(rows) { parents[SLSWindowIteratorGetWindowID(rows)] = SLSWindowIteratorGetParentID(rows) }
        return parents
    }

    private static func systemSpaces() -> DesktopSpaces {
        // Tracking does not start either then, which is what fails the check.
        guard SpaceCallsAreAvailable() else { return DesktopSpaces(current: 0, visible: [], all: []) }
        let connection = CGSMainConnectionID()
        let displays = CGSCopyManagedDisplaySpaces(connection) as? [[String: Any]] ?? []
        let all = displays.flatMap { $0["Spaces"] as? [[String: Any]] ?? [] }.compactMap { $0["id64"] as? UInt64 }
        let visible = displays.compactMap { ($0["Current Space"] as? [String: Any])?["id64"] as? UInt64 }
        return DesktopSpaces(current: CGSGetActiveSpace(connection), visible: visible, all: all)
    }
}
#endif
