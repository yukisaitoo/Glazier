#if DEBUG
import AppKit
import Switcher

/// One step of the check that macOS's Command Tab comes back however a Glazier that took it goes away.
/// `scripts/probe-command-tab.sh` runs the steps one after another, each in a copy of its own, and reads the
/// state between them. A step that takes Command Tab leaves the Mac without it for about a second.
@MainActor
enum CommandTabProbe {
    struct Result: Encodable {
        var step = ""
        var processID = ProcessInfo.processInfo.processIdentifier
        var callsExist = false
        var wasOnAtStart = true
        /// After `take`, for the steps that take: false is what is wanted.
        var isOnAfterTaking: Bool?
        var error: String?
    }

    /// `write` is called before the step ends the process, since two of the steps never return.
    static func run(step: String, write: (Result) -> Void) async {
        var result = Result(step: step, callsExist: SystemCommandTab.isAvailable, wasOnAtStart: SystemCommandTab.isOn)
        guard result.callsExist else { return write(result) }
        switch step {
        case "state":
            write(result)
        case "repair":
            // With the app running, Command Tab is off because the app holds it, and nothing is broken.
            if OtherCopies.includeTheApp {
                result.error = "Glazier is running and holds Command Tab: quit it, or turn its window switcher off"
            } else {
                SystemCommandTab.repair()
            }
            write(result)
        case "take-quit", "take-wait", "take-trap":
            guard result.wasOnAtStart else {
                result.error = "Command Tab was already off, so something else holds it: nothing was taken"
                return write(result)
            }
            SystemCommandTab.take()
            result.isOnAfterTaking = SystemCommandTab.isOn
            if SystemCommandTab.isOn { result.error = "macOS still answers Command Tab: nothing was taken" }
            write(result)
            // "take-quit" returns, and the probe runner then quits the app the ordinary way.
            if step == "take-wait" { try? await Task.sleep(for: .seconds(20)) }
            if step == "take-trap" { fatalError("the probe's crash on purpose") }
        default:
            result.error = "unknown step \(step)"
            write(result)
        }
    }
}
#endif
