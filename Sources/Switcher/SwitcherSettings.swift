import Foundation
import Settings

/// The window switcher's settings, as plain values.
public struct SwitcherSettings: Equatable, Sendable {
    public var isEnabled: Bool
    public var exceptions: [AppException]

    // A dev build starts with the feature off, so that it and a running release build never both act on one key press.
    #if DEBUG
    public static let isEnabledKey = SettingKey(.switcher, "enabled", default: false)
    #else
    public static let isEnabledKey = SettingKey(.switcher, "enabled", default: true)
    #endif
    /// The exceptions as JSON text, readable with `defaults read`. Empty until the user changes the list.
    public static let exceptionsKey = SettingKey(.switcher, "exceptions", default: "")

    public init(isEnabled: Bool, exceptions: [AppException] = AppException.builtIn) {
        self.isEnabled = isEnabled
        self.exceptions = exceptions
    }

    public init(from store: SettingsStore) {
        isEnabled = store.value(Self.isEnabledKey)
        exceptions = Self.exceptions(fromJSON: store.value(Self.exceptionsKey))
    }

    public func write(to store: SettingsStore) {
        store.set(isEnabled, for: Self.isEnabledKey)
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
