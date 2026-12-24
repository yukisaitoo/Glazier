#if DEBUG
import AppKit
import DesktopModel
import Input
import PrivateAPI
import SpaceSwitchCore
import Switcher

/// Reads everything the app depends on that a macOS update could take away, and changes nothing: the
/// permissions, the private calls (one that would change something is only looked for), an event tap, the system's
/// shortcut list, the list the switcher would show, and how long pictures of the windows take. Run through
/// `scripts/doctor.sh`.
@MainActor
enum DoctorProbe {
    enum Verdict: String, Encodable {
        case passed
        case failed
        /// There was nothing to try it on.
        case inconclusive
        /// A measurement, or something to look at. It cannot fail.
        case information
    }

    struct Check: Encodable {
        let name: String
        let verdict: Verdict
        let detail: String

        init(name: String, _ verdict: Verdict, detail: String) {
            (self.name, self.verdict, self.detail) = (name, verdict, detail)
        }

        init(name: String, passed: Bool, detail: String) {
            self.init(name: name, passed ? .passed : .failed, detail: detail)
        }
    }

    struct Result: Encodable {
        let permissions: PermissionProbe.Result
        let checks: [Check]
        let failed: [String]
        let inconclusive: [String]
        /// Whether nothing failed. What was inconclusive does not count as passed: see `inconclusive`.
        let allPassed: Bool

        init(permissions: PermissionProbe.Result, checks: [Check]) {
            (self.permissions, self.checks) = (permissions, checks)
            failed = checks.filter { $0.verdict == .failed }.map(\.name)
            inconclusive = checks.filter { $0.verdict == .inconclusive }.map(\.name)
            allPassed = failed.isEmpty
        }
    }

    /// `keyTap` adds a check that listens to the keyboard for a moment. macOS may answer it with a permission
    /// prompt, so it only runs when asked for.
    static func run(keyTap: Bool) async -> Result {
        var checks = spaceChecks() + [
            eventFormat(), permissionCalls(), eventTap(), systemShortcuts(), dockWindows(), windowManagerGesture(),
            windowListTimes(), DockTree.doctorCheck(), systemCommandTab(), directSpaceSwitch(),
            activeMenuBarDisplay()
        ] + WindowTrackingDoctorChecks.all()
        if keyTap { checks.append(listenOnlyKeyTap()) }
        Desktop.capturesPictures = CGPreflightScreenCaptureAccess()
        let tracked = spaceListIsReadable() ? await trackedDesktop()
            : Check(name: trackedName, passed: false, detail: "not started: the Space list is missing or has changed")
        checks.append(tracked)
        // These two need the windows the check before has waited for.
        if tracked.verdict != .failed { checks += [switcherList(), await pictureTimes()] }
        return Result(permissions: await PermissionProbe.run(request: false), checks: checks)
    }

    private static let trackedName = "tracked windows and spaces agree with macOS"

    /// Whether every part of the Space list is there that `Spaces` in `WindowTracking` reads without asking. Tracking
    /// would crash on another list, and this report would be lost with it.
    private static func spaceListIsReadable() -> Bool {
        guard SpaceCallsAreAvailable(), let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else {
            return false
        }
        func hasNumber(_ space: Any?) -> Bool { (space as? [String: Any])?["id64"] is UInt64 }
        return displays.allSatisfy { display in
            display["Display Identifier"] is String && hasNumber(display["Current Space"])
                && (display["Spaces"] as? [Any])?.allSatisfy(hasNumber) == true
        }
    }

    private static func switcherList() -> Check {
        let list = SwitcherListProbe.read()
        let missing = list.onScreenButNotListed.map { "\($0.owner) \($0.id)" }
        let detail = "\(list.list.count) of \(list.tracked) windows listed"
            + (list.isInOrder ? "" : ", not in order") + (missing.isEmpty ? "" : ", on screen and not listed: \(missing)")
        let name = "switcher list has every window on screen, in order"
        // Mission Control is up, or nothing is open.
        guard list.mayShow, !list.list.isEmpty else { return Check(name: name, .inconclusive, detail: detail) }
        return Check(name: name, passed: list.passed, detail: detail)
    }

    private static func pictureTimes() async -> Check {
        let name = "pictures of ordinary windows land"
        guard Desktop.capturesPictures else { return Check(name: name, .inconclusive, detail: "Screen Recording is not granted") }
        let times = await PictureTimesProbe.measure(rounds: 2)
        // The first round warms ScreenCaptureKit up.
        let missing = times.apps.filter { $0.rounds.last?.missing.contains("ordinary") == true }.map(\.app)
        let detail = "\(times.apps.count) apps, the slowest waited \(times.slowestLast) ms for its last picture"
            + (missing.isEmpty ? "" : ", did not land in the last round for: \(missing)")
        guard !times.apps.isEmpty else { return Check(name: name, .inconclusive, detail: "no window") }
        return Check(name: name, passed: missing.isEmpty, detail: detail)
    }

    private static func spaceChecks() -> [Check] {
        guard SpaceCallsAreAvailable() else { return [Check(name: "space calls exist", passed: false, detail: "at least one is missing")] }
        let connection = CGSMainConnectionID()
        let displays = CGSCopyManagedDisplaySpaces(connection) as? [[String: Any]] ?? []
        let listed = Set(displays.flatMap { $0["Spaces"] as? [[String: Any]] ?? [] }.compactMap { $0["id64"] as? UInt64 })
        let current = Set(displays.compactMap { ($0["Current Space"] as? [String: Any])?["id64"] as? UInt64 })
        let active = CGSGetActiveSpace(connection)
        return [
            Check(name: "space calls exist", passed: true, detail: "all four"),
            Check(name: "window server connection", passed: connection != 0, detail: "\(connection)"),
            Check(
                name: "space list", passed: !listed.isEmpty && spaceListIsReadable(),
                detail: "\(displays.count) displays, \(listed.count) Spaces"),
            Check(name: "active space is a current space", passed: current.contains(active), detail: "\(active) of \(current.sorted())"),
            spacesOfAWindow(connection, among: listed)
        ]
    }

    /// Only whether the classes are there with the methods the switch calls: running one would change Space.
    private static func directSpaceSwitch() -> Check {
        let exists = DirectSpaceSwitchCallsAreAvailable()
        let rows = Desktop.spaceRows().map { "\($0.spaces.count) Spaces, \($0.spaces.filter(\.isDesktop).count) of them desktops" }
        return Check(
            name: "direct Space switch calls exist", passed: exists,
            detail: exists ? "three operations. Rows: \(rows.joined(separator: "; "))" : "a class or method is missing or has changed")
    }

    private static func spacesOfAWindow(_ connection: CGSConnectionID, among listed: Set<UInt64>) -> Check {
        let name = "spaces of a window are in the space list"
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let ordinary = windows.first { $0[kCGWindowLayer as String] as? Int == 0 }
        guard let number = ordinary?[kCGWindowNumber as String] as? Int else {
            return Check(name: name, .inconclusive, detail: "no window on screen")
        }
        let spaces = CGSCopySpacesForWindows(connection, Int32(kCGSAllSpacesMask), [number] as CFArray) as? [UInt64] ?? []
        return Check(name: name, passed: !spaces.isEmpty && listed.isSuperset(of: spaces), detail: "window \(number) is on \(spaces)")
    }

    /// Starts window tracking in this process and compares what it tracks with what macOS lists. This is the slow
    /// check: the first inventory of windows takes a few seconds.
    private static func trackedDesktop() async -> Check {
        let result = await DesktopModelProbe.run()
        let comparison = result.comparison
        var detail = "\(result.model.count) windows tracked after \(String(format: "%.1f", result.secondsToSettle)) s"
        if !result.started { detail = "tracking did not start" }
        if !result.clickTapCreated { detail += ", macOS refused the click tap" }
        if !comparison.untracked.isEmpty { detail += ", not tracked: \(comparison.untracked)" }
        if !comparison.gone.isEmpty { detail += ", gone from macOS: \(comparison.gone)" }
        if !comparison.misplaced.isEmpty { detail += ", frame differs: \(comparison.misplaced)" }
        if !comparison.spacesAgree { detail += ", Spaces differ" }
        let passed = result.started && result.clickTapCreated && comparison.passed
        if passed, result.model.isEmpty { return Check(name: trackedName, .inconclusive, detail: detail) }
        return Check(name: trackedName, passed: passed, detail: detail)
    }

    /// A Space switch is a faked swipe with extra bytes appended to its serialized form. That only works for the
    /// format the core knows. See docs/research/spaces.md "Each faked event needs a raw HID block appended to its bytes".
    private static func eventFormat() -> Check {
        let known = ssc_event_format_is_known()
        return Check(name: "serialized event format is the known one", passed: known, detail: known ? "version 2" : "not version 2")
    }

    private static func permissionCalls() -> Check {
        let answers = [
            TccCheckOwnAccess("kTCCServiceAccessibility" as CFString), TccPreflight("kTCCServiceAccessibility" as CFString),
            TccPreflight("kTCCServiceScreenCapture" as CFString)
        ]
        return Check(name: "permission calls exist", passed: !answers.contains(Int32(TccUnavailable)), detail: "\(answers)")
    }

    /// Creates a tap and removes it. The tap asks only for tablet proximity events, which no keyboard, mouse or
    /// trackpad sends, so it sees none of the user's input.
    private static func eventTap() -> Check {
        let service = EventTapService()
        let mask = CGEventMask(1) << CGEventType.tabletProximity.rawValue
        let tap = service.add("doctor", at: .cgSessionEventTap, events: mask, canSwallow: true) { _, event in event }
        tap.map(service.remove)
        return Check(name: "an event tap can be created", passed: tap != nil, detail: tap == nil ? "macOS refused" : "created and removed")
    }

    /// Whether a tap that only listens to key presses can be created with the permissions the app holds.
    /// The tap ignores what it sees and is removed at once.
    private static func listenOnlyKeyTap() -> Check {
        let heldBefore = CGPreflightListenEventAccess()
        let service = EventTapService()
        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        let tap = service.add("doctor", at: .cgSessionEventTap, events: mask, canSwallow: false) { _, event in event }
        tap.map(service.remove)
        // The preflight answers 2 while the app has no entry in the Input Monitoring list.
        let entry = TccPreflight("kTCCServiceListenEvent" as CFString)
        let detail = "listen access before: \(heldBefore), after: \(CGPreflightListenEventAccess()), input monitoring preflight: \(entry)"
        return Check(name: "a listen-only keyboard tap can be created", passed: tap != nil, detail: detail)
    }

    private static func systemShortcuts() -> Check {
        let count = SystemShortcuts.enabled().count
        return Check(name: "system shortcut list", passed: count > 0, detail: "\(count) enabled")
    }

    /// The layers of the Dock's on-screen windows. Nothing in the app reads them. Layers 18 and 20
    /// in a run made while Mission Control is open would mean that the older way of telling it works again.
    /// See docs/research/spaces.md "Mission Control cannot be detected from the Dock on macOS 27".
    private static func dockWindows() -> Check {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let ofTheDock = windows.filter { $0[kCGWindowOwnerName as String] as? String == "Dock" }
        let layers = ofTheDock.compactMap { $0[kCGWindowLayer as String] as? Int }.sorted()
        return Check(name: "dock window layers", .information, detail: "\(layers)")
    }

    /// The gesture the window manager's overlays show, which is how Mission Control is told, and
    /// the levels of its on-screen windows. With nothing up the gesture is `none`.
    /// See docs/research/spaces.md "Mission Control and App Exposé are read from the window manager's overlay windows".
    private static func windowManagerGesture() -> Check {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let owner = MissionControlOverlay.windowManagerProcessName
        let itsWindows = windows.filter { $0[kCGWindowOwnerName as String] as? String == owner }
        let levels = itsWindows.compactMap { $0[kCGWindowLayer as String] as? Int }.sorted()
        return Check(name: "window manager gesture", .information, detail: "\(MissionControl.gesture()), its window levels: \(levels)")
    }

    /// How long the two window list calls take that the Space core makes on the tap thread, one
    /// at the start of a swipe and one on every instant switch.
    /// See docs/research/main-thread.md "Work done inside a tap callback delays the user's input".
    private static func windowListTimes() -> Check {
        let calls: [(String, CGWindowListOption)] = [
            ("on screen", [.optionOnScreenOnly]), ("on screen without the desktop", [.optionOnScreenOnly, .excludeDesktopElements])
        ]
        let clock = ContinuousClock()
        let details = calls.map { name, options in
            var count = 0
            let times = (0..<50).map { _ in
                clock.measure { count = CGWindowListCopyWindowInfo(options, kCGNullWindowID).map(CFArrayGetCount) ?? 0 }
            }.sorted()
            return "\(name): median \(milliseconds(times[25])) ms, worst of 50 \(milliseconds(times[49])) ms, \(count) windows"
        }
        return Check(name: "window list call time", .information, detail: details.joined(separator: ". "))
    }

    /// Passes when the two calls for macOS's own shortcuts exist. Says whether macOS answers Command Tab now: it
    /// does not while a Glazier with the window switcher on runs, and must again once that one has quit.
    private static func systemCommandTab() -> Check {
        let exist = SystemCommandTab.isAvailable
        let detail = exist ? "macOS answers Command Tab: \(SystemCommandTab.isOn ? "yes" : "no")" : "a call is missing"
        return Check(name: "system command tab calls exist", passed: exist, detail: detail)
    }

    /// Passes on any answer. Whether the answer is the UUID of a connected display is only written down: what the call
    /// says with one display, or with "Displays have separate Spaces" off, is not known.
    /// See docs/research/private-api-inventory.md.
    private static func activeMenuBarDisplay() -> Check {
        let name = "active menu bar display call answers"
        guard MenuBarDisplayCallIsAvailable() else { return Check(name: name, passed: false, detail: "the call is missing") }
        guard let active = CGSCopyActiveMenuBarDisplayIdentifier(CGSMainConnectionID()) as String? else {
            return Check(name: name, passed: false, detail: "no answer")
        }
        let isConnected = Desktop.displays.contains { display in
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(display.id)?.takeRetainedValue() else { return false }
            return CFUUIDCreateString(nil, uuid) as String? == active
        }
        let meaning = isConnected ? "a connected display" : "no connected display's UUID"
        return Check(name: name, passed: true, detail: "\(active), \(meaning)")
    }

    private static func milliseconds(_ duration: Duration) -> String {
        let (seconds, attoseconds) = duration.components
        return String(format: "%.2f", Double(seconds) * 1000 + Double(attoseconds) / 1e15)
    }
}
#endif
