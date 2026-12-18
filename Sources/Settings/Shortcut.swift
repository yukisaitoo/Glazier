/// A key together with the modifier keys held with it.
public struct Shortcut: Codable, Hashable, Sendable {
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        // The raw values are Carbon's modifier masks (cmdKey, shiftKey, optionKey, controlKey), so a shortcut
        // goes to RegisterEventHotKey unchanged. Enforced by `ShortcutTests.modifierValuesAreCarbonMasks`.
        public static let command = Modifiers(rawValue: 0x0100)
        public static let shift = Modifiers(rawValue: 0x0200)
        public static let option = Modifiers(rawValue: 0x0800)
        public static let control = Modifiers(rawValue: 0x1000)
    }

    /// A virtual key code: the key's position on the keyboard, whatever the layout prints on it.
    public var keyCode: UInt32
    public var modifiers: Modifiers

    public init(keyCode: UInt32, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}
