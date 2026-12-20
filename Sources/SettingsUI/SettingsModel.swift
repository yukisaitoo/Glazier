import Observation
import Permissions
import Settings
import SpaceSwitching

public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case general
    #if DEBUG
    case windowSnapping
    case windowSwitcher
    #endif
    case spaces
    case shortcuts
    case permissions
    case about

    public var id: Self { self }

    /// Whether the page is a sketch: its feature is not built, its controls do nothing, and only the preview lists it.
    var isSketch: Bool {
        #if DEBUG
        [.windowSnapping, .windowSwitcher].contains(self)
        #else
        false
        #endif
    }

    public var title: String {
        switch self {
        case .general: "General"
        case .spaces: "Spaces"
        case .shortcuts: "Shortcuts"
        case .permissions: "Permissions"
        case .about: "About"
        #if DEBUG
        case .windowSnapping: "Window Snapping"
        case .windowSwitcher: "Window Switcher"
        #endif
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .spaces: "rectangle.3.group"
        case .shortcuts: "keyboard"
        case .permissions: "lock.shield"
        case .about: "info.circle"
        #if DEBUG
        case .windowSnapping: "rectangle.split.2x1"
        case .windowSwitcher: "macwindow.on.rectangle"
        #endif
        }
    }
}

/// What the settings window shows, and what it asks for when the user changes something. The window never
/// reads or writes a setting itself: the app fills this in and carries out the requests.
@MainActor
@Observable
public final class SettingsModel {
    public struct ShortcutRow: Identifiable, Equatable {
        /// The action's name.
        public let id: String
        public var title: String
        /// The heading the row goes under. The page draws one box per heading, in the order the rows come.
        public var group: String?
        public var shortcut: Shortcut?
        /// What is wrong with the shortcut and what to do about it, or nil.
        public var advice: String?

        public init(id: String, title: String, group: String? = nil, shortcut: Shortcut?, advice: String? = nil) {
            self.id = id
            self.title = title
            self.group = group
            self.shortcut = shortcut
            self.advice = advice
        }
    }

    public enum LoginItem: Equatable, Sendable {
        case off
        case enabled
        /// The user has to allow it in System Settings, under Login Items.
        case needsApproval
        /// This build cannot open at login.
        case unavailable
    }

    public var page: SettingsPage? = .general
    public var loginItem = LoginItem.off
    public var showsMenuBarItem = true
    public var shortcutRows: [ShortcutRow] = []
    public var spaces = SpaceSettings(isEnabled: false, isSmooth: false, overridesSwipe: false, detectsOverlays: true)
    public var accessibility = PermissionStatus.notGranted
    public var screenRecording = PermissionStatus.notGranted
    public var version = ""
    #if DEBUG
    /// Lists the sketch pages in the sidebar. Only the preview turns it on.
    public var showsSketchPages = false
    /// Adds to the built pages the settings their features do not have yet. Only the preview turns it on.
    public var showsSketchRows = false
    #endif

    public var setLoginItem: (Bool) -> Void = { _ in }
    public var setShowsMenuBarItem: (Bool) -> Void = { _ in }
    public var setSpaces: (SpaceSettings) -> Void = { _ in }
    public var setShortcut: (_ id: String, Shortcut?) -> Void = { _, _ in }
    public var restoreDefaultShortcuts: () -> Void = {}
    /// Called when a shortcut field starts and stops listening for keys.
    public var setRecording: (Bool) -> Void = { _ in }
    public var grant: (PermissionFlow.Step) -> Void = { _ in }

    public init() {}

    /// The pages the sidebar lists, top to bottom.
    var pages: [SettingsPage] {
        #if DEBUG
        SettingsPage.allCases.filter { showsSketchPages || !$0.isSketch }
        #else
        SettingsPage.allCases
        #endif
    }
}
