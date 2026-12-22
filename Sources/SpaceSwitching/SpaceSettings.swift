import Settings

/// The Space switching settings, as plain values.
public struct SpaceSettings: Equatable, Sendable {
    public var isEnabled: Bool
    /// Plays a fast slide instead of jumping.
    public var isSmooth: Bool
    /// A trackpad swipe between Spaces becomes an instant switch.
    public var overridesSwipe: Bool
    /// Leaves swipes alone while App Exposé is open, by looking at the Dock's windows.
    public var detectsOverlays: Bool
    /// Shows the Space's number in a box for a moment after a switch.
    public var showsNumber: Bool
    /// Picking a window on another Space goes there with no animation before focusing it. It has no row in
    /// Settings: `defaults write <bundle id> spaces.jumpsToPickedWindow -bool false` turns it off from the next
    /// launch. So it is read from the store and never written to it.
    public var jumpsToPickedWindow: Bool

    // A dev build starts with the feature off, so it cannot act on the same keys and swipes as a running
    // InstantSpaceSwitcher until the owner turns it on.
    #if DEBUG
    public static let isEnabledKey = SettingKey(.spaces, "enabled", default: false)
    #else
    public static let isEnabledKey = SettingKey(.spaces, "enabled", default: true)
    #endif
    public static let isSmoothKey = SettingKey(.spaces, "smoothSwitching", default: false)
    public static let overridesSwipeKey = SettingKey(.spaces, "swipeOverride", default: false)
    public static let detectsOverlaysKey = SettingKey(.spaces, "overlayDetection", default: true)
    public static let showsNumberKey = SettingKey(.spaces, "showsNumber", default: false)
    public static let jumpsToPickedWindowKey = SettingKey(.spaces, "jumpsToPickedWindow", default: true)

    public init(
        isEnabled: Bool, isSmooth: Bool, overridesSwipe: Bool, detectsOverlays: Bool, showsNumber: Bool = false,
        jumpsToPickedWindow: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.isSmooth = isSmooth
        self.overridesSwipe = overridesSwipe
        self.detectsOverlays = detectsOverlays
        self.showsNumber = showsNumber
        self.jumpsToPickedWindow = jumpsToPickedWindow
    }

    public init(from store: SettingsStore) {
        isEnabled = store.value(Self.isEnabledKey)
        isSmooth = store.value(Self.isSmoothKey)
        overridesSwipe = store.value(Self.overridesSwipeKey)
        detectsOverlays = store.value(Self.detectsOverlaysKey)
        showsNumber = store.value(Self.showsNumberKey)
        jumpsToPickedWindow = store.value(Self.jumpsToPickedWindowKey)
    }

    public func write(to store: SettingsStore) {
        store.set(isEnabled, for: Self.isEnabledKey)
        store.set(isSmooth, for: Self.isSmoothKey)
        store.set(overridesSwipe, for: Self.overridesSwipeKey)
        store.set(detectsOverlays, for: Self.detectsOverlaysKey)
        store.set(showsNumber, for: Self.showsNumberKey)
    }
}
