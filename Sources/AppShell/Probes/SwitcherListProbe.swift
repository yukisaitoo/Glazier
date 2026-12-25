#if DEBUG
import AppKit
import DesktopModel
import Settings
import Switcher

/// Reads the list the window switcher would show now, and every ordinary window macOS has on screen that is not in it
/// though no exception says to leave it out, which is the fault this looks for. The exceptions are the ones saved in the
/// app's settings.
@MainActor
enum SwitcherListProbe {
    struct Result {
        /// False while Mission Control or App Exposé is up: the switcher would not open.
        let mayShow: Bool
        let tracked: Int
        let listed: Int
        let onScreenButNotListed: [DesktopComparison.SystemWindow]
        let isInOrder: Bool

        var passed: Bool { mayShow && isInOrder && onScreenButNotListed.isEmpty }
    }

    /// Window tracking must have started and settled.
    static func read() -> Result {
        let mayShow = Desktop.prepareToShow()
        let exceptions = SwitcherSettings(from: SettingsStore(defaults: .standard)).exceptions
        let windows = Desktop.windows, list = SwitcherListResolver.list(of: windows, exceptions: exceptions)
        let listed = Set(list.map(\.id)), ownProcess = ProcessInfo.processInfo.processIdentifier
        let missing = DesktopModelProbe.systemWindows().filter { window in
            let bundleID = NSRunningApplication(processIdentifier: window.processID)?.bundleIdentifier
            return DesktopComparison.isOrdinary(window, among: windows, ownProcess) && !listed.contains(window.id)
                && !AppExceptionPolicy.hidesFromSwitcher(bundleID: bundleID, exceptions: exceptions)
        }
        let isInOrder = zip(list, list.dropFirst()).allSatisfy { earlier, later in
            (earlier.appName ?? "").localizedStandardCompare(later.appName ?? "") != .orderedDescending
        }
        return Result(
            mayShow: mayShow, tracked: windows.count, listed: list.count, onScreenButNotListed: missing, isInOrder: isInOrder)
    }
}
#endif
