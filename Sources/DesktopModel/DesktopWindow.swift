import CoreGraphics
import WindowTracking

/// One window, as plain values. macOS keeps each tab as a window of its own, and only the tab its window shows is one
/// here. A window the tracking holds to be gone or closing is none, though macOS still lists it.
public struct DesktopWindow: Sendable, Equatable {
    public let id: CGWindowID
    public let processID: pid_t
    public let bundleIdentifier: String?
    /// The app's name as the Dock shows it, in the user's language.
    public let appName: String?
    public let title: String
    /// Origin at the top left of the main display, as Accessibility and the window server report it.
    public let frame: CGRect?
    public let spaceIDs: [UInt64]
    public let isMinimized: Bool
    public let isFullscreen: Bool
    public let isOfHiddenApp: Bool
    /// 0 for the window focused last, counting up.
    public let focusRank: Int
    /// Counts up with each window the tracking comes to know, so the older of two windows has the lower number.
    public let creationOrder: Int
    /// The commands the window's own title bar offers a button for, or would take without one.
    public var offeredCommands = Set(Command.allCases)
    /// The text of the red badge on the app's Dock icon, as `Desktop.refreshDockBadges` last read it.
    public var dockBadge: String?

    /// What the three buttons of a window's title bar do, in the order the title bar has them.
    public enum Command: Sendable, CaseIterable {
        case close
        /// Into the Dock, or back out of it.
        case toggleMinimized
        case toggleFullScreen
    }

    public init(
        id: CGWindowID, processID: pid_t, bundleIdentifier: String?, appName: String? = nil, title: String, frame: CGRect?,
        spaceIDs: [UInt64], isMinimized: Bool, isFullscreen: Bool, isOfHiddenApp: Bool, focusRank: Int,
        creationOrder: Int = 0
    ) {
        self.id = id
        self.processID = processID
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.title = title
        self.frame = frame
        self.spaceIDs = spaceIDs
        self.isMinimized = isMinimized
        self.isFullscreen = isFullscreen
        self.isOfHiddenApp = isOfHiddenApp
        self.focusRank = focusRank
        self.creationOrder = creationOrder
    }

    init(_ record: TrackingEngine.WindowRecord) {
        self.init(
            id: record.windowID, processID: record.processID, bundleIdentifier: record.bundleIdentifier, appName: record.appName,
            title: record.title, frame: record.frame, spaceIDs: record.spaceIDs, isMinimized: record.isMinimized,
            isFullscreen: record.isFullscreen, isOfHiddenApp: record.isOfHiddenApp, focusRank: record.focusRank,
            creationOrder: record.creationOrder)
        offeredCommands = Set(Command.allCases.filter { record.offeredCommands.contains($0.engineCommand) })
        dockBadge = record.dockBadge
    }
}

extension DesktopWindow.Command {
    var engineCommand: TrackingEngine.WindowCommand {
        switch self {
        case .close: .close
        case .toggleMinimized: .toggleMinimized
        case .toggleFullScreen: .toggleFullScreen
        }
    }
}
