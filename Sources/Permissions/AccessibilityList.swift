/// How System Settings hands out Accessibility, which decides what the user is told to do there.
/// See docs/research/permissions.md "From macOS 27.3 Accessibility is given for the whole Mac or for single apps".
public enum AccessibilityList: Sendable {
    /// A list of apps, each with a switch.
    case switches
    /// A list the user adds an app to, choosing how much it may control.
    case override

    public static let current: Self = if #available(macOS 27.3, *) { .override } else { .switches }

    /// The list's name in System Settings > Privacy & Security.
    var name: String {
        switch self {
        case .switches: "Device Control and Data Access"
        case .override: "System & App Protection Override"
        }
    }
}
