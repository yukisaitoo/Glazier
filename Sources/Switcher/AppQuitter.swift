import AppKit

/// Q in the switcher asks the selected window's app to quit, and Option Q ends it. `QuitPolicy` decides what a
/// press does, and this carries it out.
@MainActor
final class AppQuitter {
    /// Sends the request: an ordinary quit, or with `kills` an end the app has no say in. False when it could
    /// not be sent, as for a process that is not ours to signal.
    private let send: (pid_t, _ kills: Bool) -> Bool

    init(send: @escaping (pid_t, _ kills: Bool) -> Bool) {
        self.send = send
    }

    /// A press of Q, or of Option Q with `isForced`, with a window of this app selected. `willAct` runs just before a
    /// request is sent.
    func press(processID: pid_t, isForced: Bool, willAct: () -> Void) {
        let action = QuitPolicy.action(
            isForced: isForced, isOwnProcess: processID == ProcessInfo.processInfo.processIdentifier,
            isFinder: NSRunningApplication(processIdentifier: processID)?.bundleIdentifier == "com.apple.finder")
        switch action {
        case .refuse: NSSound.beep()
        case .quitOwnProcess:
            _ = send(processID, false)
        case .quit, .kill:
            willAct()
            if !send(processID, action == .kill) { NSSound.beep() }
        }
    }
}
