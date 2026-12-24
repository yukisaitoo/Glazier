import Observation
import Permissions
import Settings
import Snapping
import SpaceSwitching
import Switcher

public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case general
    case windowSnapping
    case windowSwitcher
    case spaces
    case shortcuts
    case permissions
    case about

    public var id: Self { self }

    /// The pages as the sidebar lists them, top to bottom, in the groups it keeps apart: the app, its features, the rest.
    /// `SettingsPageTests` checks that no page is left out.
    public static let groups: [[Self]] = [[.general], [.windowSnapping, .windowSwitcher, .spaces], [.shortcuts, .permissions, .about]]

    public var title: String {
        switch self {
        case .general: "General"
        case .spaces: "Spaces"
        case .shortcuts: "Shortcuts"
        case .permissions: "Permissions"
        case .about: "About"
        case .windowSnapping: "Window Snapping"
        case .windowSwitcher: "Window Switcher"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .spaces: "rectangle.3.group"
        case .shortcuts: "keyboard"
        case .permissions: "lock.shield"
        case .about: "info.circle"
        case .windowSnapping: "rectangle.split.2x1"
        case .windowSwitcher: "macwindow.on.rectangle"
        }
    }
}

/// What the settings window shows, and what it asks for when the user changes something. The window never
/// reads or writes a setting itself: the app fills this in and carries out the requests.
@MainActor
@Observable
public final class SettingsModel {
    public struct ShortcutRow: Identifiable, Equatable {
        /// The action's name, which `setShortcut` takes. A row for a key that is not an action, such as one that works
        /// only while the switcher is open, has an ID of its own.
        public let id: String
        public var title: String
        /// The heading the row goes under. The page draws one box per heading, in the order the rows come.
        public var group: String?
        public var shortcut: Shortcut?
        /// What is wrong with the shortcut and what to do about it, or nil.
        public var advice: String?
        /// The keys of a row that only shows them, any one of which does what the row says. Such a row has no
        /// `shortcut` and nothing to record.
        public var fixedKeys: [Shortcut]
        /// False while the row's feature is off: its shortcut does nothing then, and cannot be changed.
        public var isEnabled: Bool

        public init(
            id: String, title: String, group: String? = nil, shortcut: Shortcut?, advice: String? = nil, fixedKeys: [Shortcut] = [],
            isEnabled: Bool = true
        ) {
            self.id = id
            self.title = title
            self.group = group
            self.shortcut = shortcut
            self.advice = advice
            self.fixedKeys = fixedKeys
            self.isEnabled = isEnabled
        }
    }

    public enum LoginItem: Equatable, Sendable {
        case off
        case enabled
        /// The user has to allow it in System Settings, under Login Items.
        case needsApproval
    }

    public var page = SettingsPage.general {
        // Whoever has moved on from About is not to be taken back to the page before it.
        didSet { if page != .about { pageBeforeAbout = nil } }
    }
    /// The page `showAbout` took the place of.
    private var pageBeforeAbout: SettingsPage?
    public var loginItem = LoginItem.off
    public var showsMenuBarItem = true
    public var shortcutRows: [ShortcutRow] = []
    public var spaces = SpaceSettings(isEnabled: false, overridesSwipe: false, detectsOverlays: true)
    public var snapping = SnapSettings(isEnabled: false)
    public var switcher = SwitcherSettings(isEnabled: false)
    public var accessibility = PermissionStatus.notGranted
    public var screenRecording = PermissionStatus.notGranted
    /// The parts that are switched on and do not run.
    public var startFailures: [StartFailure.Part: StartFailure] = [:]
    /// Whether macOS too tiles a window dragged to a screen edge.
    public var macOSTilesOnDrag = false
    public var version = ""

    public var setLoginItem: (Bool) -> Void = { _ in }
    public var setShowsMenuBarItem: (Bool) -> Void = { _ in }
    public var setSpaces: (SpaceSettings) -> Void = { _ in }
    public var setSnapping: (SnapSettings) -> Void = { _ in }
    public var setSwitcher: (SwitcherSettings) -> Void = { _ in }
    public var setShortcut: (_ id: String, Shortcut?) -> Void = { _, _ in }
    public var restoreDefaultShortcuts: () -> Void = {}
    /// Called when a shortcut field starts and stops listening for keys.
    public var setRecording: (Bool) -> Void = { _ in }
    public var grant: (PermissionFlow.Step) -> Void = { _ in }

    public init() {}

    /// Shows About in place of the open page, until `leaveAbout`.
    public func showAbout() {
        if page != .about { pageBeforeAbout = page }
        page = .about
    }

    /// Goes back to the page `showAbout` took the place of, if About is still open.
    public func leaveAbout() {
        if page == .about, let pageBeforeAbout { page = pageBeforeAbout }
        pageBeforeAbout = nil
    }
}
