import DesktopModel
import Foundation

/// Which windows the switcher lists, in what order, and where the selection starts.
public enum SwitcherListResolver {
    /// Every tracked window but the background tabs, which their window stands for, and the windows of an app
    /// the exceptions hide. Minimised windows, windows of hidden apps, full screen windows and windows on other
    /// Spaces are all listed. The order is by app name, then title, as Finder sorts names, then the older window
    /// first: it never follows which window was used last, so a window keeps its place while the list is open.
    public static func list(of windows: [DesktopWindow], exceptions: [AppException]) -> [DesktopWindow] {
        windows.filter { window in
            !window.isInactiveTab && !AppExceptionPolicy.hidesFromSwitcher(bundleID: window.bundleIdentifier, exceptions: exceptions)
        }.sorted(by: isOrderedBefore)
    }

    /// The window the user is on, so that opening the switcher and picking at once changes nothing: the listed
    /// window focused last while an app is in front, or else the first one. Nil for an empty list.
    public static func startIndex(in list: [DesktopWindow], hasFrontmostApp: Bool) -> Int? {
        guard hasFrontmostApp else { return list.isEmpty ? nil : 0 }
        return list.indices.min { list[$0].focusRank < list[$1].focusRank }
    }

    static func isOrderedBefore(_ one: DesktopWindow, _ other: DesktopWindow) -> Bool {
        let byApp = (one.appName ?? "").localizedStandardCompare(other.appName ?? "")
        guard byApp == .orderedSame else { return byApp == .orderedAscending }
        let byTitle = one.title.localizedStandardCompare(other.title)
        guard byTitle == .orderedSame else { return byTitle == .orderedAscending }
        return one.creationOrder < other.creationOrder
    }
}
