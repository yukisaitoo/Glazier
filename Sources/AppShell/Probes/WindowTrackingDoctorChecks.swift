#if DEBUG
import AppKit
import PrivateAPI

/// The read-only checks of the private calls window tracking makes. Each compares a private call's answer with
/// what a public call says. The calls that change something (registering for notifications, bringing a
/// process forward, posting an event) are only checked for being there.
@MainActor
enum WindowTrackingDoctorChecks {
    private typealias Check = DoctorProbe.Check

    static func all() -> [DoctorProbe.Check] {
        guard WindowTrackingCallsAreAvailable(), SpaceCallsAreAvailable() else {
            return [Check(name: "window tracking calls exist", passed: false, detail: "at least one is missing")]
        }
        let connection = CGSMainConnectionID()
        let windows = ordinaryWindowsOnScreen()
        return [
            Check(name: "window tracking calls exist", passed: true, detail: "all 23"),
            windowQuery(connection, windows), currentSpaceOfTheMainDisplay(connection), windowsOfTheCurrentSpaces(connection, windows),
            windowProperty(connection, windows), processSerialNumber(), windowOfAnAccessibilityElement(windows)
        ]
    }

    private struct ListedWindow {
        let number: CGWindowID
        let pid: pid_t
        let frame: CGRect
    }

    private static func ordinaryWindowsOnScreen() -> [ListedWindow] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap { window in
            guard let number = window[kCGWindowNumber as String] as? CGWindowID, let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                let frame = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { return nil }
            return ListedWindow(number: number, pid: pid, frame: frame)
        }
    }

    /// See docs/research/window-server.md "One query reads every field of many windows".
    private static func windowQuery(_ connection: CGSConnectionID, _ listed: [ListedWindow]) -> Check {
        let name = "window query answers as the window list does"
        guard !listed.isEmpty else { return Check(name: name, .inconclusive, detail: "no window on screen") }
        let query = SLSWindowQueryWindows(connection, listed.map(\.number) as CFArray, Int32(kSLSWindowQueryTitles))
        let rows = SLSWindowQueryResultCopyWindows(query)
        var matching = 0, differing = [CGWindowID]()
        while SLSWindowIteratorAdvance(rows) {
            let number = SLSWindowIteratorGetWindowID(rows)
            let window = listed.first { $0.number == number }
            let same = window.map { $0.pid == SLSWindowIteratorGetPID(rows) && $0.frame == SLSWindowIteratorGetBounds(rows) }
            if same == true { matching += 1 } else { differing.append(number) }
        }
        let detail = "\(matching) of \(listed.count) windows match" + (differing.isEmpty ? "" : ", differing: \(differing)")
        return Check(name: name, passed: matching == listed.count, detail: detail)
    }

    private static func currentSpaceOfTheMainDisplay(_ connection: CGSConnectionID) -> Check {
        let name = "current space of the main display is in the space list"
        guard let number = NSScreen.main?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
            let uuid = CGDisplayCreateUUIDFromDisplayID(number).map({ CFUUIDCreateString(nil, $0.takeRetainedValue()) }) ?? nil
        else { return Check(name: name, passed: false, detail: "no main screen") }
        let displays = CGSCopyManagedDisplaySpaces(connection) as? [[String: Any]] ?? []
        // "Main" is the one entry for all displays while "Displays have separate Spaces" is off.
        let listed = displays.first { [uuid as String, "Main"].contains($0["Display Identifier"] as? String) }
        let expected = (listed?["Current Space"] as? [String: Any])?["id64"] as? UInt64
        let answered = CGSManagedDisplayGetCurrentSpace(connection, uuid)
        let detail = "\(answered), the list says \(expected.map(String.init) ?? "nothing")"
        return Check(name: name, passed: expected == answered, detail: detail)
    }

    /// The Space each display is showing: the public list has the windows of all displays.
    private static func windowsOfTheCurrentSpaces(_ connection: CGSConnectionID, _ listed: [ListedWindow]) -> Check {
        var mustHave: UInt64 = 0, mustNotHave: UInt64 = 0
        let displays = CGSCopyManagedDisplaySpaces(connection) as? [[String: Any]] ?? []
        let spaces = displays.compactMap { ($0["Current Space"] as? [String: Any])?["id64"] as? UInt64 } as CFArray
        let options = UInt32(kCGSCopyWindowsScreenSaverLevel)
        let numbers = CGSCopyWindowsWithOptionsAndTags(connection, 0, spaces, options, &mustHave, &mustNotHave) as? [CGWindowID] ?? []
        let missing = listed.map(\.number).filter { !numbers.contains($0) }
        let detail = "\(numbers.count) windows" + (missing.isEmpty ? "" : ", without the on-screen windows \(missing)")
        let name = "windows of the current spaces include those on screen"
        return Check(name: name, passed: !numbers.isEmpty && missing.isEmpty, detail: detail)
    }

    /// Passes on the call's status alone: without Screen Recording the title itself may be withheld.
    private static func windowProperty(_ connection: CGSConnectionID, _ listed: [ListedWindow]) -> Check {
        let name = "window property call answers"
        guard let window = listed.first else { return Check(name: name, .inconclusive, detail: "no window on screen") }
        var value: AnyObject?
        let status = CGSCopyWindowProperty(connection, window.number, "kCGSWindowTitle" as CFString, &value)
        return Check(name: name, passed: status == .success, detail: "status \(status.rawValue), a title: \(value is String)")
    }

    private static func processSerialNumber() -> Check {
        var serialNumber = ProcessSerialNumber(), information = ProcessInfoRec()
        information.processInfoLength = UInt32(MemoryLayout<ProcessInfoRec>.size)
        let found = ProcessSerialNumberForPID(getpid(), &serialNumber)
        let read = ProcessInformationForSerialNumber(&serialNumber, &information)
        let isNamed = serialNumber.highLongOfPSN != 0 || serialNumber.lowLongOfPSN != 0
        let detail = "status \(found) and \(read), process type \(String(format: "%08x", information.processType))"
        return Check(name: "process serial number of this process", passed: found == noErr && read == noErr && isNamed, detail: detail)
    }

    /// Reads the window list of the app that owns the frontmost ordinary window, through Accessibility, and asks
    /// for the window number behind each element, which must be that of a window of the app. An app can have a surface
    /// that Accessibility leaves out, such as a full-screen window's toolbar. Waits on that app for at most a second.
    private static func windowOfAnAccessibilityElement(_ listed: [ListedWindow]) -> Check {
        let name = "window number of an accessibility element"
        guard let front = listed.first else { return Check(name: name, .inconclusive, detail: "no window on screen") }
        let app = AXUIElementCreateApplication(front.pid)
        AXUIElementSetMessagingTimeout(app, 1)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        guard status == .success, let elements = value as? [AXUIElement] else {
            return Check(name: name, passed: false, detail: "could not read the windows of process \(front.pid): \(status.rawValue)")
        }
        guard !elements.isEmpty else {
            return Check(name: name, .inconclusive, detail: "process \(front.pid) lists no window")
        }
        let numbers = elements.map { element in
            var number = CGWindowID(0)
            return _AXUIElementGetWindow(element, &number) == .success ? number : 0
        }
        let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        let ofThatApp = Set(all.filter { $0[kCGWindowOwnerPID as String] as? pid_t == front.pid }
            .compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        let onScreen = listed.filter { $0.pid == front.pid }.map(\.number).sorted()
        let detail = "\(numbers) for process \(front.pid), whose on-screen windows are \(onScreen)"
        return Check(name: name, passed: !ofThatApp.isDisjoint(with: numbers), detail: detail)
    }
}
#endif
