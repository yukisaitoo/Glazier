import Foundation
import Settings

/// The window switcher's settings, as plain values.
public struct SwitcherSettings: Equatable, Sendable {
    public var isEnabled: Bool
    /// True: the switcher stays open when Command comes up, and a window is picked with Return or a click.
    /// False: letting go of Command picks the selected window.
    public var staysOpenOnRelease: Bool
    public var size: SwitcherMetrics.Size
    public var showOn: SwitcherScreenResolver.ShowOn
    public var exceptions: [AppException]
    /// Resting the pointer on a running app's Dock icon shows a panel of that app's windows.
    public var showsDockPreviews = true
    /// How large a Dock preview shows each window. `size` is the switcher's alone.
    public var dockPreviewSize = SwitcherMetrics.Size.medium
    /// False: a Dock preview lists the app's windows on every Space. True: only those on a Space that is showing.
    public var dockPreviewsCurrentSpaceOnly = false

    public static let isEnabledKey = SettingKey(.switcher, "enabled", default: true)
    public static let staysOpenOnReleaseKey = SettingKey(.switcher, "staysOpenOnRelease", default: true)
    /// Stored by name: `small`, `medium` or `large`.
    public static let sizeKey = SettingKey(.switcher, "size", default: SwitcherMetrics.Size.medium.rawValue)
    /// Stored by name: `activeScreen`, `screenWithPointer` or `screenWithMenuBar`.
    public static let showOnKey = SettingKey(.switcher, "showOn", default: SwitcherScreenResolver.ShowOn.activeScreen.rawValue)
    /// The exceptions as JSON text, readable with `defaults read`. Only a list that differs from the built-in one
    /// is stored, so that a user who never changed theirs gets the built-in list of whichever version runs.
    public static let exceptionsKey = SettingKey(.switcher, "exceptions", default: "")
    public static let showsDockPreviewsKey = SettingKey(.switcher, "dockPreviews", default: true)
    /// Stored by name, as `sizeKey` is.
    public static let dockPreviewSizeKey = SettingKey(.switcher, "dockPreviewSize", default: SwitcherMetrics.Size.medium.rawValue)
    public static let dockPreviewsCurrentSpaceOnlyKey = SettingKey(.switcher, "dockPreviewsCurrentSpaceOnly", default: false)

    public init(
        isEnabled: Bool, staysOpenOnRelease: Bool = true, size: SwitcherMetrics.Size = .medium,
        showOn: SwitcherScreenResolver.ShowOn = .activeScreen, exceptions: [AppException] = AppException.builtIn
    ) {
        self.isEnabled = isEnabled
        self.staysOpenOnRelease = staysOpenOnRelease
        self.size = size
        self.showOn = showOn
        self.exceptions = exceptions
    }

    public init(from store: SettingsStore) {
        isEnabled = store.value(Self.isEnabledKey)
        staysOpenOnRelease = store.value(Self.staysOpenOnReleaseKey)
        // A name this version does not know reads as the default.
        size = SwitcherMetrics.Size(rawValue: store.value(Self.sizeKey)) ?? .medium
        showOn = SwitcherScreenResolver.ShowOn(rawValue: store.value(Self.showOnKey)) ?? .activeScreen
        exceptions = Self.exceptions(fromJSON: store.value(Self.exceptionsKey))
        showsDockPreviews = store.value(Self.showsDockPreviewsKey)
        dockPreviewSize = SwitcherMetrics.Size(rawValue: store.value(Self.dockPreviewSizeKey)) ?? .medium
        dockPreviewsCurrentSpaceOnly = store.value(Self.dockPreviewsCurrentSpaceOnlyKey)
    }

    public func write(to store: SettingsStore) {
        store.set(isEnabled, for: Self.isEnabledKey)
        store.set(staysOpenOnRelease, for: Self.staysOpenOnReleaseKey)
        store.set(size.rawValue, for: Self.sizeKey)
        store.set(showOn.rawValue, for: Self.showOnKey)
        store.set(showsDockPreviews, for: Self.showsDockPreviewsKey)
        store.set(dockPreviewSize.rawValue, for: Self.dockPreviewSizeKey)
        store.set(dockPreviewsCurrentSpaceOnly, for: Self.dockPreviewsCurrentSpaceOnlyKey)
        guard exceptions != AppException.builtIn else { return store.reset(Self.exceptionsKey) }
        store.set(Self.json(for: exceptions), for: Self.exceptionsKey)
    }

    /// The built-in list for text that was never written or is not a JSON array. An entry that cannot be read is
    /// left out and the others are kept, so one entry from a later version does not cost the user their list.
    static func exceptions(fromJSON text: String) -> [AppException] {
        guard !text.isEmpty, let decoded = try? JSONDecoder().decode(LossyDecodableArray<AppException>.self, from: Data(text.utf8))
        else { return AppException.builtIn }
        return decoded.elements
    }

    static func json(for exceptions: [AppException]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(exceptions)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}
