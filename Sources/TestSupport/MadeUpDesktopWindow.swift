import CoreGraphics
import DesktopModel

extension DesktopWindow {
    /// An ordinary window of one app on one Space, for a test that says only what matters to it.
    public static func madeUp(
        _ id: CGWindowID, processID: pid_t = 500, bundleIdentifier: String? = nil, appName: String? = nil, title: String = "",
        frame: CGRect? = nil, spaceIDs: [UInt64] = [4], isMinimized: Bool = false, isFullscreen: Bool = false,
        isOfHiddenApp: Bool = false, isInactiveTab: Bool = false, focusRank: Int = 0, creationOrder: Int = 0,
        tabSiblingIDs: [CGWindowID] = []
    ) -> DesktopWindow {
        DesktopWindow(
            id: id, processID: processID, bundleIdentifier: bundleIdentifier, appName: appName, title: title, frame: frame,
            spaceIDs: spaceIDs, isMinimized: isMinimized, isFullscreen: isFullscreen, isOfHiddenApp: isOfHiddenApp,
            isInactiveTab: isInactiveTab, focusRank: focusRank, creationOrder: creationOrder, tabSiblingIDs: tabSiblingIDs)
    }
}
