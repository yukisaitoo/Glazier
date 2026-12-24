#if DEBUG
import AppKit
import DesktopModel
import Settings
import Switcher

/// Starts window tracking in this short-lived process, waits for its first inventory, and writes out the list the
/// window switcher would show now, in its order, with the window the selection would start on. Beside it: the
/// tracked windows the list leaves out and why, and every ordinary window macOS has on screen that is not in the
/// list though nothing says to leave it out, which is the fault this probe looks for. It shows nothing and moves
/// nothing. The exceptions are the ones saved in the app's settings.
@MainActor
enum SwitcherListProbe {
    struct Entry: Encodable {
        let id: CGWindowID
        let app: String
        let title: String
        let state: String
    }

    struct Result: Encodable {
        var started = false
        /// False while Mission Control or App Exposé is up: the switcher would not open.
        var mayShow = false
        var hasFrontmostApp = false
        var tracked = 0
        var startsOn: Entry?
        var list: [Entry] = []
        var leftOutAsBackgroundTabs: [Entry] = []
        var leftOutByAnException: [Entry] = []
        var onScreenButNotListed: [DesktopComparison.SystemWindow] = []
        var isInOrder = false
        var passed = false
    }

    static func run() async -> Result {
        guard Desktop.start() else { return Result() }
        await DesktopModelProbe.settleWithTabs()
        return read()
    }

    /// The list as it is now. Window tracking must have started and settled.
    static func read() -> Result {
        var result = Result(started: true)
        result.mayShow = Desktop.prepareToShow()
        result.hasFrontmostApp = Desktop.hasFrontmostApp
        let exceptions = SwitcherSettings(from: SettingsStore(defaults: .standard)).exceptions
        let windows = Desktop.windows, list = SwitcherListResolver.list(of: windows, exceptions: exceptions)
        result.tracked = windows.count
        result.list = list.map(describe)
        result.startsOn = SwitcherListResolver.startIndex(in: list, hasFrontmostApp: result.hasFrontmostApp).map { describe(list[$0]) }
        result.leftOutAsBackgroundTabs = windows.filter(\.isInactiveTab).map(describe)
        result.leftOutByAnException = windows.filter { isHidden($0.bundleIdentifier, exceptions) }.map(describe)
        let listed = Set(list.map(\.id)), ownProcess = ProcessInfo.processInfo.processIdentifier
        result.onScreenButNotListed = DesktopModelProbe.systemWindows().filter { window in
            let bundleID = NSRunningApplication(processIdentifier: window.processID)?.bundleIdentifier
            return DesktopComparison.isOrdinary(window, among: windows, ownProcess) && !listed.contains(window.id)
                && !isHidden(bundleID, exceptions)
        }
        result.isInOrder = zip(list, list.dropFirst()).allSatisfy { earlier, later in
            (earlier.appName ?? "").localizedStandardCompare(later.appName ?? "") != .orderedDescending
        }
        result.passed = result.mayShow && result.isInOrder && result.onScreenButNotListed.isEmpty
        return result
    }

    private static func isHidden(_ bundleID: String?, _ exceptions: [AppException]) -> Bool {
        AppExceptionPolicy.hidesFromSwitcher(bundleID: bundleID, exceptions: exceptions)
    }

    private static func describe(_ window: DesktopWindow) -> Entry {
        let states = [
            window.isMinimized ? "minimised" : nil, window.isFullscreen ? "full screen" : nil,
            window.isOfHiddenApp ? "app hidden" : nil, window.isInactiveTab ? "background tab" : nil,
            window.tabSiblingIDs.isEmpty ? nil : "\(window.tabSiblingIDs.count) tabs"
        ]
        return Entry(
            id: window.id, app: window.appName ?? window.bundleIdentifier ?? "process \(window.processID)", title: window.title,
            state: states.compactMap { $0 }.joined(separator: ", "))
    }
}
#endif
