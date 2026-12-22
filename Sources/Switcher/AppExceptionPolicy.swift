/// Whether an app exception applies: three separate questions that share one rule for which apps an entry
/// stands for.
public enum AppExceptionPolicy {
    /// An entry stands for the app with that bundle ID and for every app whose ID continues it after a dot:
    /// `com.foo` covers `com.foo` and `com.foo.bar`, not `com.foobar`. An entry that ends in a dot covers only
    /// the IDs under it. An empty entry covers nothing.
    public static func covers(_ entry: String, bundleID: String) -> Bool {
        guard !entry.isEmpty else { return false }
        return bundleID == entry || bundleID.hasPrefix(entry.hasSuffix(".") ? entry : entry + ".")
    }

    public static func hidesFromSwitcher(bundleID: String?, exceptions: [AppException]) -> Bool {
        applies(to: bundleID, exceptions) { $0.isHiddenFromSwitcher }
    }

    /// Whether the switcher's shortcut is left alone while this app is in front. `isFullScreen` is whether the
    /// app is in full screen where the user is now.
    public static func switchesShortcutOff(bundleID: String?, isFullScreen: Bool, exceptions: [AppException]) -> Bool {
        applies(to: bundleID, exceptions) { $0.shortcutOff == .always || ($0.shortcutOff == .inFullScreen && isFullScreen) }
    }

    public static func leavesOutOfDockPreviews(bundleID: String?, exceptions: [AppException]) -> Bool {
        applies(to: bundleID, exceptions) { $0.isLeftOutOfDockPreviews }
    }

    private static func applies(to bundleID: String?, _ exceptions: [AppException], _ rule: (AppException) -> Bool) -> Bool {
        guard let bundleID else { return false }
        return exceptions.contains { covers($0.bundleIdentifier, bundleID: bundleID) && rule($0) }
    }
}
