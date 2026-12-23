/// One row of the app exceptions list: what the switcher does differently for one app.
public struct AppException: Codable, Equatable, Sendable {
    /// A bundle ID, or the beginning of one: `AppExceptionPolicy.covers` says which apps it stands for.
    public var bundleIdentifier: String
    public var isHiddenFromSwitcher: Bool
    /// While the app is in front the switcher does not answer Command Tab, and the keys reach the app.
    public var ignoresCommandTab: Bool
    public var isLeftOutOfDockPreviews: Bool

    public init(
        bundleIdentifier: String, isHiddenFromSwitcher: Bool = false, ignoresCommandTab: Bool = false,
        isLeftOutOfDockPreviews: Bool = false
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.isHiddenFromSwitcher = isHiddenFromSwitcher
        self.ignoresCommandTab = ignoresCommandTab
        self.isLeftOutOfDockPreviews = isLeftOutOfDockPreviews
    }

    /// The list a new user starts with. FaceTime is left out of the switcher and of Dock previews. The remote
    /// desktop and virtual machine apps show another computer's screen, and Command Tab pressed in one is meant
    /// for that computer.
    public static let builtIn: [AppException] = [
        AppException(bundleIdentifier: "com.apple.FaceTime", isHiddenFromSwitcher: true, isLeftOutOfDockPreviews: true),
        AppException(bundleIdentifier: "com.McAfee.McAfeeSafariHost", isHiddenFromSwitcher: true)
    ] + [
        "com.apple.ScreenSharing", "com.microsoft.rdc.macos", "com.teamviewer.TeamViewer", "org.virtualbox.app.VirtualBoxVM",
        "com.parallels.", "com.citrix.XenAppViewer", "com.citrix.receiver.icaviewer.mac", "com.nicesoftware.dcvviewer",
        "com.vmware.fusion", "com.utmapp.UTM"
    ].map { AppException(bundleIdentifier: $0, ignoresCommandTab: true) }
}
