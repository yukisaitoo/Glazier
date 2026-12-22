/// The part of the app a setting belongs to. It becomes the prefix of the stored key, because every
/// feature shares one preferences domain.
public enum SettingOwner: String, Sendable {
    case general
    case permissions
    case shortcuts
    case spaces
    case snapping
    case switcher
}

/// The name a setting is stored under, the type it holds, and the value it has until the user changes it.
public struct SettingKey<Value: Codable & Sendable>: Sendable {
    public let name: String
    public let defaultValue: Value

    public init(_ owner: SettingOwner, _ name: String, default defaultValue: Value) {
        self.name = "\(owner.rawValue).\(name)"
        self.defaultValue = defaultValue
    }
}
