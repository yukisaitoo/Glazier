import AppKit

/// Q in the switcher asks the selected window's app to quit, and Option Q ends it. `QuitPolicy` decides what a
/// press does, and this finds out what the policy needs and carries its answer out.
@MainActor
final class AppQuitter {
    /// Sends the request: an ordinary quit, or with `kills` an end the app has no say in. False when it could
    /// not be sent, as for a process that is not ours to signal.
    private let send: (pid_t, _ kills: Bool) -> Bool

    init(send: @escaping (pid_t, _ kills: Bool) -> Bool) {
        self.send = send
    }

    /// A press of Q, or of Option Q with `isForced`, with a window of this app selected. `isStillSelected` is
    /// asked again after the look at launchd's files, which takes a moment and is made off the main thread.
    /// `willAct` runs just before a request is sent.
    func press(processID: pid_t, isForced: Bool, isStillSelected: @escaping () -> Bool, willAct: @escaping () -> Void) {
        let isOwnProcess = processID == ProcessInfo.processInfo.processIdentifier
        // Quitting this app does not depend on whether macOS restarts it.
        guard !isOwnProcess else {
            return carryOut(QuitPolicy.action(isForced: isForced, isOwnProcess: true, isRestartedByMacos: false), processID, willAct)
        }
        let executable = NSRunningApplication(processIdentifier: processID)?.executableURL?.path
        // Not on the queue for window commands: a hung app's commands hold its places there for seconds, and a
        // hung app is what the kill is for.
        Task {
            let isRestartedByMacos = await Task.detached(priority: .userInitiated) {
                executable.map(Self.launchdRestarts) ?? false
            }.value
            guard isStillSelected() else { return }
            let action = QuitPolicy.action(isForced: isForced, isOwnProcess: false, isRestartedByMacos: isRestartedByMacos)
            carryOut(action, processID, willAct)
        }
    }

    private func carryOut(_ action: QuitPolicy.Action, _ processID: pid_t, _ willAct: () -> Void) {
        switch action {
        case .refuse: NSSound.beep()
        case .quitOwnProcess:
            _ = send(processID, false)
        case .quit:
            willAct()
            if !send(processID, false) { NSSound.beep() }
        case .kill:
            willAct()
            if !send(processID, true) { NSSound.beep() }
        }
    }

    /// Whether one of the user session's launchd job files keeps this program alive: see
    /// `QuitPolicy.restartsAfterKill`. It reads every job file, a few hundred of them.
    private nonisolated static func launchdRestarts(_ executablePath: String) -> Bool {
        ["/System/Library/LaunchAgents", "/Library/LaunchAgents", NSHomeDirectory() + "/Library/LaunchAgents"].contains { folder in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).contains { name in
                guard name.hasSuffix(".plist"), let data = FileManager.default.contents(atPath: folder + "/" + name),
                    let job = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return false }
                return QuitPolicy.restartsAfterKill(job, executablePath: executablePath)
            }
        }
    }
}
