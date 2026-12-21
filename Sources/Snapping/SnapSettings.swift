import Settings

/// The window snapping settings, as plain values.
public struct SnapSettings: Equatable, Sendable {
    public var isEnabled: Bool
    /// Pressing a half's shortcut again goes on to two thirds, then one third.
    public var cyclesSizes: Bool

    // A dev build starts with the feature off, so that it and a running release build never both act on one key press.
    #if DEBUG
    public static let isEnabledKey = SettingKey(.snapping, "enabled", default: false)
    #else
    public static let isEnabledKey = SettingKey(.snapping, "enabled", default: true)
    #endif
    public static let cyclesSizesKey = SettingKey(.snapping, "cyclesSizes", default: true)

    public init(isEnabled: Bool, cyclesSizes: Bool = true) {
        self.isEnabled = isEnabled
        self.cyclesSizes = cyclesSizes
    }

    public init(from store: SettingsStore) {
        isEnabled = store.value(Self.isEnabledKey)
        cyclesSizes = store.value(Self.cyclesSizesKey)
    }

    public func write(to store: SettingsStore) {
        store.set(isEnabled, for: Self.isEnabledKey)
        store.set(cyclesSizes, for: Self.cyclesSizesKey)
    }
}
