import Settings

/// The window snapping settings, as plain values.
public struct SnapSettings: Equatable, Sendable {
    public var isEnabled: Bool
    /// Pressing a half's shortcut again goes on to two thirds, then one third.
    public var cyclesSizes: Bool
    /// A window dragged to the top or a side edge of the screen snaps there when it is let go.
    public var snapsOnDrag: Bool
    /// A snapped window that is dragged away gets back the size it had before.
    public var restoresSizeOnDrag: Bool

    // A dev build starts with the feature off, so that it and a running release build never both act on one key press.
    #if DEBUG
    public static let isEnabledKey = SettingKey(.snapping, "enabled", default: false)
    #else
    public static let isEnabledKey = SettingKey(.snapping, "enabled", default: true)
    #endif
    public static let cyclesSizesKey = SettingKey(.snapping, "cyclesSizes", default: true)
    public static let snapsOnDragKey = SettingKey(.snapping, "snapsOnDrag", default: true)
    public static let restoresSizeOnDragKey = SettingKey(.snapping, "restoresSizeOnDrag", default: true)

    public init(isEnabled: Bool, cyclesSizes: Bool = true, snapsOnDrag: Bool = true, restoresSizeOnDrag: Bool = true) {
        self.isEnabled = isEnabled
        self.cyclesSizes = cyclesSizes
        self.snapsOnDrag = snapsOnDrag
        self.restoresSizeOnDrag = restoresSizeOnDrag
    }

    public init(from store: SettingsStore) {
        isEnabled = store.value(Self.isEnabledKey)
        cyclesSizes = store.value(Self.cyclesSizesKey)
        snapsOnDrag = store.value(Self.snapsOnDragKey)
        restoresSizeOnDrag = store.value(Self.restoresSizeOnDragKey)
    }

    public func write(to store: SettingsStore) {
        store.set(isEnabled, for: Self.isEnabledKey)
        store.set(cyclesSizes, for: Self.cyclesSizesKey)
        store.set(snapsOnDrag, for: Self.snapsOnDragKey)
        store.set(restoresSizeOnDrag, for: Self.restoresSizeOnDragKey)
    }
}
