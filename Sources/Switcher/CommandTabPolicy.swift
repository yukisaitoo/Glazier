/// Whose Command Tab it should be, macOS's or the switcher's, whenever something it depends on has changed. macOS's
/// own is off only while the switcher's hotkey can answer, so that the keys always open one of the two.
public enum CommandTabPolicy {
    public struct Facts: Equatable, Sendable {
        /// Whether the window switcher is running.
        public var isSwitcherRunning: Bool
        /// Whether the app has its hotkeys registered. Not before it has started, while a shortcut is being recorded, or
        /// once a new copy is taking over.
        public var hotkeysAreOn: Bool
        /// Whether macOS turned the switcher's hotkey down when it was last asked for.
        public var hotkeyWasRefused: Bool
        /// Whether the hotkey is left out on purpose: the app in front gets Command Tab itself.
        public var frontAppGetsCommandTab: Bool
        /// Whether Command Tab was last given up because the hotkey was refused.
        public var isGivenUp: Bool

        public init(
            isSwitcherRunning: Bool, hotkeysAreOn: Bool, hotkeyWasRefused: Bool, frontAppGetsCommandTab: Bool, isGivenUp: Bool
        ) {
            self.isSwitcherRunning = isSwitcherRunning
            self.hotkeysAreOn = hotkeysAreOn
            self.hotkeyWasRefused = hotkeyWasRefused
            self.frontAppGetsCommandTab = frontAppGetsCommandTab
            self.isGivenUp = isGivenUp
        }
    }

    public enum Effect: Equatable, Sendable {
        /// Leave everything as it is.
        case nothing
        /// Switch macOS's off.
        case take
        /// Switch macOS's back on: there is no switcher.
        case giveBack
        /// Switch macOS's back on, and tell the user that another app has the keys.
        case giveUp
    }

    public static func effect(_ facts: Facts) -> Effect {
        guard facts.isSwitcherRunning else { return .giveBack }
        guard facts.hotkeysAreOn else { return .nothing }
        guard !facts.hotkeyWasRefused else { return .giveUp }
        // Leaving the hotkey out also forgets that it was refused, which says nothing about whether the keys are free.
        return facts.frontAppGetsCommandTab && facts.isGivenUp ? .nothing : .take
    }
}
