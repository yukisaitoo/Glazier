import Settings

/// The Space switching settings, as plain values.
public struct SpaceSettings: Equatable, Sendable {
    public var isEnabled: Bool
    /// A trackpad swipe between Spaces becomes an instant switch.
    public var overridesSwipe: Bool
    /// Shows the Space's number in a box for a moment after a switch.
    public var showsNumber: Bool

    public static let isEnabledKey = SettingKey(.spaces, "enabled", default: true)
    public static let overridesSwipeKey = SettingKey(.spaces, "swipeOverride", default: false)
    public static let showsNumberKey = SettingKey(.spaces, "showsNumber", default: false)

    public init(isEnabled: Bool, overridesSwipe: Bool, showsNumber: Bool = false) {
        self.isEnabled = isEnabled
        self.overridesSwipe = overridesSwipe
        self.showsNumber = showsNumber
    }

    public init(from store: SettingsStore) {
        isEnabled = store.value(Self.isEnabledKey)
        overridesSwipe = store.value(Self.overridesSwipeKey)
        showsNumber = store.value(Self.showsNumberKey)
    }

    public func write(to store: SettingsStore) {
        store.set(isEnabled, for: Self.isEnabledKey)
        store.set(overridesSwipe, for: Self.overridesSwipeKey)
        store.set(showsNumber, for: Self.showsNumberKey)
    }
}
