/// One row of the app exceptions list: what the switcher does differently for one app.
public struct AppException: Codable, Equatable, Sendable {
    /// When the switcher's shortcut is left to the app in front.
    public enum ShortcutOff: String, Codable, CaseIterable, Sendable {
        case never
        case always
        case inFullScreen
    }

    /// A bundle ID, or the beginning of one: `AppExceptionPolicy.covers` says which apps it stands for.
    public var bundleIdentifier: String
    public var isHiddenFromSwitcher: Bool
    public var shortcutOff: ShortcutOff
    public var isLeftOutOfDockPreviews: Bool

    public init(
        bundleIdentifier: String, isHiddenFromSwitcher: Bool = false, shortcutOff: ShortcutOff = .never,
        isLeftOutOfDockPreviews: Bool = false
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.isHiddenFromSwitcher = isHiddenFromSwitcher
        self.shortcutOff = shortcutOff
        self.isLeftOutOfDockPreviews = isLeftOutOfDockPreviews
    }

    /// The list a new user starts with. FaceTime is left out of the switcher and of Dock previews. The remote
    /// desktop and virtual machine apps show another computer's screen, and in full screen Command Tab is meant
    /// for that computer.
    public static let builtIn: [AppException] = [
        AppException(bundleIdentifier: "com.apple.FaceTime", isHiddenFromSwitcher: true, isLeftOutOfDockPreviews: true),
        AppException(bundleIdentifier: "com.McAfee.McAfeeSafariHost", isHiddenFromSwitcher: true)
    ] + [
        "com.apple.ScreenSharing", "com.microsoft.rdc.macos", "com.teamviewer.TeamViewer", "org.virtualbox.app.VirtualBoxVM",
        "com.parallels.", "com.citrix.XenAppViewer", "com.citrix.receiver.icaviewer.mac", "com.nicesoftware.dcvviewer",
        "com.vmware.fusion", "com.utmapp.UTM"
    ].map { AppException(bundleIdentifier: $0, shortcutOff: .inFullScreen) }
}
