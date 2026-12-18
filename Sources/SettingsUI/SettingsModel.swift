import Observation
import Permissions
import Settings

public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case general
    case shortcuts
    case permissions
    case about

    public var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .shortcuts: "Shortcuts"
        case .permissions: "Permissions"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .permissions: "lock.shield"
        case .about: "info.circle"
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
        public var shortcut: Shortcut?
        /// What is wrong with the shortcut and what to do about it, or nil.
        public var advice: String?

        public init(id: String, title: String, shortcut: Shortcut?, advice: String? = nil) {
            self.id = id
            self.title = title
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
    public var accessibility = PermissionStatus.notGranted
    public var screenRecording = PermissionStatus.notGranted
    public var version = ""

    public var setLoginItem: (Bool) -> Void = { _ in }
    public var setShowsMenuBarItem: (Bool) -> Void = { _ in }
    public var setShortcut: (_ id: String, Shortcut?) -> Void = { _, _ in }
    public var restoreDefaultShortcuts: () -> Void = {}
    /// Called when a shortcut field starts and stops listening for keys.
    public var setRecording: (Bool) -> Void = { _ in }
    public var grant: (PermissionFlow.Step) -> Void = { _ in }

    public init() {}
}
