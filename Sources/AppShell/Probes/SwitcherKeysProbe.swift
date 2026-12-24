#if DEBUG
import Actions
import AppKit
import DesktopModel
import Input
import Switcher

/// Runs the window switcher for a while in this short-lived copy, with Command Tab taken from macOS, and writes
/// out what its keys did: each Command Tab, each Tab coming up, each change of Command and each key in the panel
/// it heard, whether Command read as down, and what the key policy decided. The panel is the real one on the real
/// windows, and picking a window brings it forward. The first half runs with "the panel stays open", the second,
/// after a double beep, with "letting go of Command picks". macOS's own app switcher must not appear in between.
/// Command Tab is given back at the end. Whoever runs it presses the keys themselves.
/// Run through `scripts/probe-switcher-keys.sh`.
@MainActor
enum SwitcherKeysProbe {
    struct Heard: Encodable {
        var seconds = 0.0
        var staysOpenOnRelease = true
        var event = ""
        var commandReadAsDown = false
        var decided: [String] = []
    }

    struct Result: Encodable {
        var error: String?
        var seconds = 0
        var hotkeyRegistered = false
        var tapCreated = false
        var macOSAnsweredCommandTabWhileTaken: Bool?
        var macOSAnswersCommandTabAfterwards: Bool?
        /// Whether window tracking listed the switcher's own panel as a window at any time. It must not.
        var panelWasListedAsAWindow = false
        var heard: [Heard] = []
    }

    static func run(seconds: Int) async -> Result {
        var result = Result(seconds: seconds)
        guard SystemCommandTab.isAvailable else { return fail(&result, "macOS lacks a call for its own shortcuts") }
        guard SystemCommandTab.isOn else { return fail(&result, "Command Tab is already off: quit the Glazier that holds it first") }
        guard Desktop.start() else { return fail(&result, "window tracking did not start") }
        await DesktopModelProbe.settle()
        let taps = EventTapService(), registry = HotkeyRegistry()
        var settings = SwitcherSettings(isEnabled: true, staysOpenOnRelease: true)
        guard let switcher = WindowSwitcher(taps: taps, settings: settings) else {
            return fail(&result, "macOS refused the modifier key tap")
        }
        defer { switcher.stop() }
        result.tapCreated = true
        let began = ProcessInfo.processInfo.systemUptime
        var heard: [Heard] = []
        var ownWindowListed = false
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        switcher.onHeard = { event, commandIsDown, effects in
            if Desktop.windows.contains(where: { $0.processID == ownProcess }) { ownWindowListed = true }
            heard.append(Heard(
                seconds: ProcessInfo.processInfo.systemUptime - began, staysOpenOnRelease: settings.staysOpenOnRelease,
                event: String(describing: event), commandReadAsDown: commandIsDown, decided: effects.map { String(describing: $0) }))
        }
        registry.onFire = { id in
            if id == Action.showSwitcherBackward.rawValue { switcher.backTriggerPressed() } else { switcher.triggerPressed() }
        }
        registry.onRelease = { _ in switcher.triggerReleased() }
        registry.table = HotkeyPlan.table(features: [.switcher]) { _ in nil }
        result.hotkeyRegistered = registry.failures.isEmpty
        guard result.hotkeyRegistered else { return fail(&result, "macOS refused the hotkey: \(registry.failures)") }
        SystemCommandTab.take()
        defer { SystemCommandTab.giveBack() }
        result.macOSAnsweredCommandTabWhileTaken = SystemCommandTab.isOn
        NSSound.beep()
        try? await Task.sleep(for: .seconds(seconds / 2))
        // The second half starts from a closed panel in the other mode.
        switcher.close()
        settings.staysOpenOnRelease = false
        switcher.update(settings)
        NSSound.beep()
        try? await Task.sleep(for: .milliseconds(300))
        NSSound.beep()
        try? await Task.sleep(for: .seconds(seconds - seconds / 2))
        registry.table = HotkeyTable()
        SystemCommandTab.giveBack()
        result.macOSAnswersCommandTabAfterwards = SystemCommandTab.isOn
        NSSound.beep()
        result.heard = heard
        result.panelWasListedAsAWindow = ownWindowListed
        return result
    }

    private static func fail(_ result: inout Result, _ message: String) -> Result {
        result.error = message
        return result
    }
}
#endif
