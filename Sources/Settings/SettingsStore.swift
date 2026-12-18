import Foundation

/// Typed reads and writes of the app's settings.
public struct SettingsStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// A stored value of the wrong type reads as the default.
    public func value<Value>(_ key: SettingKey<Value>) -> Value {
        guard let stored = defaults.object(forKey: key.name) else { return key.defaultValue }
        if let data = stored as? Data { return (try? JSONDecoder().decode(Value.self, from: data)) ?? key.defaultValue }
        return stored as? Value ?? key.defaultValue
    }

    /// Booleans, numbers and strings are stored as themselves, so `defaults write` can set them. Anything else is stored as JSON.
    public func set<Value>(_ value: Value, for key: SettingKey<Value>) {
        switch value {
        case is Bool, is Int, is Double, is String: defaults.set(value, forKey: key.name)
        default: defaults.set(try? JSONEncoder().encode(value), forKey: key.name)
        }
    }

    /// Removes the stored value instead of writing the default, so a later version's default applies.
    public func reset<Value>(_ key: SettingKey<Value>) {
        defaults.removeObject(forKey: key.name)
    }
}
