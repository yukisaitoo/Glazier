import Foundation

/// Whether macOS itself tiles a window that is dragged to a screen edge. It would then act on the same drag as
/// drag to snap. The settings are only read, never written.
/// See docs/research/input.md "macOS has its own snapping of dragged windows, set in com.apple.WindowManager".
public enum SystemTiling {
    /// Side edges and top edge.
    static let keys = ["EnableTilingByEdgeDrag", "EnableTopTilingByEdgeDrag"]

    public static var isOn: Bool {
        let domain = "com.apple.WindowManager" as CFString
        // It asks for the latest values. A change was seen without it in a trial on macOS 27.2.1.
        // See docs/research/ui-and-build.md "A change to another app's preferences is seen at the next read".
        CFPreferencesAppSynchronize(domain)
        return isOn { CFPreferencesCopyAppValue($0 as CFString, domain) as? Bool }
    }

    /// A key that was never written counts as on.
    static func isOn(_ value: (String) -> Bool?) -> Bool {
        keys.contains { value($0) ?? true }
    }
}
