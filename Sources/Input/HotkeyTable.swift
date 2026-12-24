import Carbon.HIToolbox
import Settings

/// Which shortcut each hotkey has, and what is wrong with any of them.
public struct HotkeyTable: Equatable, Sendable {
    public enum Problem: Hashable, Sendable {
        /// Other hotkeys in the table have the same shortcut. Holds their IDs in order.
        case sharedWith([String])
        /// The shortcut has neither Command nor Control and is not a function key, so it would take a
        /// keystroke people type with, such as Shift A or Option E, away from every app.
        case needsCommandOrControl
        /// An enabled macOS shortcut uses the same keys.
        case usedBySystem
        /// A hotkey the app holds itself, which the user cannot change, has this shortcut. Holds its ID.
        case reservedFor(String)

        /// A system shortcut does not stop a registration: macOS keeps its own shortcuts registered even when
        /// they are turned off. See docs/research/input.md "A Carbon hotkey can be registered exclusively".
        var blocksRegistration: Bool { self != .usedBySystem }
    }

    public struct Changes: Equatable, Sendable {
        public var removed: Set<String> = []
        public var added: [String: Shortcut] = [:]
    }

    /// The hotkeys the user can change.
    public var shortcuts: [String: Shortcut]
    /// The hotkeys the app holds itself. They are registered whatever `shortcuts` holds, and nothing is ever
    /// reported against them: one of `shortcuts` on the same keys is the one with the problem.
    public var fixed: [String: Shortcut]
    /// Whether `fixed` is registered now. While it is not, its keys are still reserved: a user's shortcut on them would
    /// otherwise start to work just when the keys are left to the app in front.
    public var registersFixed = true

    public init(_ shortcuts: [String: Shortcut] = [:], fixed: [String: Shortcut] = [:]) {
        self.shortcuts = shortcuts
        self.fixed = fixed
    }

    /// Every hotkey that has a problem, with its problems. A hotkey with none is left out.
    public func problems(systemShortcuts: Set<Shortcut> = []) -> [String: [Problem]] {
        let holders = Dictionary(grouping: shortcuts.keys, by: { shortcuts[$0] })
        return shortcuts.reduce(into: [:]) { result, entry in
            var found: [Problem] = []
            let others = (holders[entry.value] ?? []).filter { $0 != entry.key }.sorted()
            if !others.isEmpty { found.append(.sharedWith(others)) }
            if let holder = fixed.filter({ $0.value == entry.value }).keys.min() { found.append(.reservedFor(holder)) }
            if !Self.hasRequiredModifier(entry.value) { found.append(.needsCommandOrControl) }
            if systemShortcuts.contains(entry.value) { found.append(.usedBySystem) }
            if !found.isEmpty { result[entry.key] = found }
        }
    }

    /// The hotkeys that may be registered with macOS.
    public var registrable: [String: Shortcut] {
        let blocked = problems().filter { $0.value.contains(where: \.blocksRegistration) }
        let free = shortcuts.filter { blocked[$0.key] == nil }
        return registersFixed ? free.merging(fixed) { _, fixed in fixed } : free
    }

    /// What to unregister and then register to get from `old` to this table. A hotkey whose shortcut changed is in both.
    public func changes(from old: HotkeyTable) -> Changes {
        let (before, after) = (old.registrable, registrable)
        return Changes(removed: Set(before.filter { after[$0.key] != $0.value }.keys), added: after.filter { before[$0.key] != $0.value })
    }

    private static func hasRequiredModifier(_ shortcut: Shortcut) -> Bool {
        !shortcut.modifiers.isDisjoint(with: [.command, .control]) || functionKeys.contains(shortcut.keyCode)
    }

    private static let functionKeys = Set([
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ].map(UInt32.init))
}
