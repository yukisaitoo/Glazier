import PrivateAPI
import Synchronization

/// macOS's own Command Tab and Command Shift Tab. The Dock answers them before any app's hotkey is heard, so the
/// switcher can only be on Command Tab while they are switched off. The switch is one for the whole login and
/// outlives this process: whoever takes it must give it back on every way out.
/// See docs/research/input.md "Turning off a system shortcut outlives the app".
public enum SystemCommandTab {
    private static let isTaken = Atomic<Bool>(false)
    private static let shortcuts = [Int32(kCGSHotKeyCommandTab), Int32(kCGSHotKeyCommandShiftTab)]

    /// False when macOS lacks one of the two private calls. Then nothing here does anything.
    public static var isAvailable: Bool { SystemShortcutCallsAreAvailable() }

    /// Whether macOS answers Command Tab itself right now. True when that cannot be asked.
    public static var isOn: Bool {
        guard isAvailable else { return true }
        return CGSIsSymbolicHotKeyEnabled(Int32(kCGSHotKeyCommandTab))
    }

    /// Switches macOS's two shortcuts off. False, with nothing changed, when it cannot be done.
    @discardableResult
    public static func take() -> Bool {
        guard isAvailable else { return false }
        isTaken.store(true, ordering: .sequentiallyConsistent)
        set(false)
        return !isOn
    }

    /// Switches them back on if this process switched them off. Safe on any thread and more than once.
    public static func giveBack() {
        guard isTaken.exchange(false, ordering: .sequentiallyConsistent) else { return }
        set(true)
    }

    /// Switches them on whoever switched them off: for the start of a run, after one that died holding them.
    public static func repair() {
        guard isAvailable else { return }
        isTaken.store(false, ordering: .sequentiallyConsistent)
        set(true)
    }

    /// The release build and the dev build share the one switch. The bundle ID of the other of the two.
    public static func siblingBundleID(of bundleID: String) -> String {
        bundleID.hasSuffix(".dev") ? String(bundleID.dropLast(4)) : bundleID + ".dev"
    }

    private static func set(_ isOn: Bool) {
        guard isAvailable else { return }
        for shortcut in shortcuts { CGSSetSymbolicHotKeyEnabled(shortcut, isOn) }
    }
}
