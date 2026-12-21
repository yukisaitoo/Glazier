#if DEBUG
import AppKit
import DesktopModel
import Input
import PrivateAPI
import SpaceSwitchCore

/// Reads everything the app depends on that a macOS update could take away, and changes nothing: the
/// permissions, each private call, an event tap, the system's shortcut list. Run through `scripts/doctor.sh`.
@MainActor
enum DoctorProbe {
    struct Check: Encodable {
        let name: String
        let passed: Bool
        let detail: String
    }

    struct Result: Encodable {
        let macOS: String
        let commit: String
        let permissions: PermissionProbe.Result
        let checks: [Check]
        let allPassed: Bool
    }

    /// `keyTap` adds a check that listens to the keyboard for a moment. macOS may answer it with a permission
    /// prompt, so it only runs when asked for.
    static func run(keyTap: Bool) async -> Result {
        var checks = spaceChecks() + [
            eventFormat(), permissionCalls(), eventTap(), systemShortcuts(), dockWindows(), windowManagerGesture(),
            windowListTimes(), windowQuery()
        ]
        if keyTap { checks.append(listenOnlyKeyTap()) }
        return Result(
            macOS: ProcessInfo.processInfo.operatingSystemVersionString,
            commit: Bundle.main.infoDictionary?["GitCommitHash"] as? String ?? "not bundled",
            permissions: await PermissionProbe.run(request: false),
            checks: checks, allPassed: checks.allSatisfy(\.passed)
        )
    }

    private static func spaceChecks() -> [Check] {
        guard SpaceCallsAreAvailable() else { return [Check(name: "space calls exist", passed: false, detail: "at least one is missing")] }
        let connection = CGSMainConnectionID()
        let displays = CGSCopyManagedDisplaySpaces(connection) as? [[String: Any]] ?? []
        let listed = Set(displays.flatMap { $0["Spaces"] as? [[String: Any]] ?? [] }.compactMap { $0["ManagedSpaceID"] as? UInt64 })
        let current = Set(displays.compactMap { ($0["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? UInt64 })
        let active = CGSGetActiveSpace(connection)
        return [
            Check(name: "space calls exist", passed: true, detail: "all four"),
            Check(name: "window server connection", passed: connection != 0, detail: "\(connection)"),
            Check(name: "space list", passed: !listed.isEmpty, detail: "\(displays.count) displays, \(listed.count) Spaces"),
            Check(name: "active space is a current space", passed: current.contains(active), detail: "\(active) of \(current.sorted())"),
            spacesOfAWindow(connection, among: listed)
        ]
    }

    private static func spacesOfAWindow(_ connection: CGSConnectionID, among listed: Set<UInt64>) -> Check {
        let name = "spaces of a window are in the space list"
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let ordinary = windows.first { $0[kCGWindowLayer as String] as? Int == 0 }
        guard let number = ordinary?[kCGWindowNumber as String] as? Int else {
            return Check(name: name, passed: false, detail: "no window on screen")
        }
        // 7 means every kind of Space.
        let spaces = CGSCopySpacesForWindows(connection, 7, [number] as CFArray) as? [UInt64] ?? []
        return Check(name: name, passed: !spaces.isEmpty && listed.isSuperset(of: spaces), detail: "window \(number) is on \(spaces)")
    }

    /// Asks the window server about every ordinary window on screen in one query, and compares each row's owner
    /// and frame with the public window list's.
    /// See docs/research/window-server.md "One query reads every field of many windows".
    private static func windowQuery() -> Check {
        let name = "window query answers as the window list does"
        guard WindowQueryCallsAreAvailable() else { return Check(name: name, passed: false, detail: "at least one call is missing") }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        var listed = [CGWindowID: (pid: pid_t, frame: CGRect)]()
        for window in windows where window[kCGWindowLayer as String] as? Int == 0 {
            guard let number = window[kCGWindowNumber as String] as? CGWindowID, let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                let frame = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { continue }
            listed[number] = (pid, frame)
        }
        guard !listed.isEmpty else { return Check(name: name, passed: false, detail: "no window on screen") }
        let query = SLSWindowQueryWindows(CGSMainConnectionID(), Array(listed.keys) as CFArray, Int32(kSLSWindowQueryTitles))
        let rows = SLSWindowQueryResultCopyWindows(query)
        var matching = 0, differing = [CGWindowID]()
        while SLSWindowIteratorAdvance(rows) {
            let number = SLSWindowIteratorGetWindowID(rows)
            let same = listed[number].map { $0.pid == SLSWindowIteratorGetPID(rows) && $0.frame == SLSWindowIteratorGetBounds(rows) }
            if same == true { matching += 1 } else { differing.append(number) }
        }
        let detail = "\(matching) of \(listed.count) windows match" + (differing.isEmpty ? "" : ", differing: \(differing)")
        return Check(name: name, passed: matching == listed.count, detail: detail)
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
        let tap = service.add(at: .cgSessionEventTap, events: mask, canSwallow: true) { _, event in event }
        tap.map(service.remove)
        return Check(name: "an event tap can be created", passed: tap != nil, detail: tap == nil ? "macOS refused" : "created and removed")
    }

    /// Whether a tap that only listens to key presses can be created with the permissions the app holds.
    /// The tap ignores what it sees and is removed at once.
    private static func listenOnlyKeyTap() -> Check {
        let heldBefore = CGPreflightListenEventAccess()
        let service = EventTapService()
        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        let tap = service.add(at: .cgSessionEventTap, events: mask, canSwallow: false) { _, event in event }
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

    /// Not a pass or fail: the layers of the Dock's on-screen windows, which is what Mission Control detection reads.
    private static func dockWindows() -> Check {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let ofTheDock = windows.filter { $0[kCGWindowOwnerName as String] as? String == "Dock" }
        let layers = ofTheDock.compactMap { $0[kCGWindowLayer as String] as? Int }.sorted()
        return Check(name: "dock window layers", passed: true, detail: "\(layers)")
    }

    /// Not a pass or fail: the gesture the window manager's overlays show, which is how Mission Control is told, and
    /// the levels of its on-screen windows. With nothing up the gesture is `none`.
    /// See docs/research/spaces.md "Mission Control and App Exposé are read from the window manager's overlay windows".
    private static func windowManagerGesture() -> Check {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let owner = MissionControlOverlay.windowManagerProcessName
        let itsWindows = windows.filter { $0[kCGWindowOwnerName as String] as? String == owner }
        let levels = itsWindows.compactMap { $0[kCGWindowLayer as String] as? Int }.sorted()
        return Check(name: "window manager gesture", passed: true, detail: "\(MissionControl.gesture()), its window levels: \(levels)")
    }

    /// Not a pass or fail: how long the two window list calls take that the Space core makes on the tap thread, one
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
        return Check(name: "window list call time", passed: true, detail: details.joined(separator: ". "))
    }

    private static func milliseconds(_ duration: Duration) -> String {
        let (seconds, attoseconds) = duration.components
        return String(format: "%.2f", Double(seconds) * 1000 + Double(attoseconds) / 1e15)
    }
}
#endif
