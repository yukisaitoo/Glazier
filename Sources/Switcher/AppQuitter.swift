import AppKit

/// Q in the switcher: asks the selected window's app to quit, and on a later press ends it. `QuitPolicy` decides
/// which, and this finds out what the policy needs and carries its answer out.
@MainActor
final class AppQuitter {
    /// Sends the request: an ordinary quit, or with `kills` an end the app has no say in. False when it could
    /// not be sent, as for a process that is not ours to signal.
    private let send: (pid_t, _ kills: Bool) -> Bool
    /// Seconds that only ever count up, for telling how long ago a request was made.
    private let now: () -> TimeInterval
    /// The app this showing of the switcher last asked to quit, and when, in seconds of uptime.
    private var request: (processID: pid_t, at: TimeInterval)?

    init(send: @escaping (pid_t, _ kills: Bool) -> Bool, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        (self.send, self.now) = (send, now)
    }

    /// The switcher has opened: an app asked to quit at an earlier showing is not killed by the first press now.
    func reset() {
        request = nil
    }

    /// A press of Q with a window of this app selected. `isStillSelected` is asked again after the look at
    /// launchd's files, which takes a moment and is made off the main thread. `willAct` runs just before a
    /// request is sent.
    func press(processID: pid_t, isRepeat: Bool, isStillSelected: @escaping () -> Bool, willAct: @escaping () -> Void) {
        let decide = { [request, now] (isRestartedByMacos: Bool) in
            QuitPolicy.action(
                isARepeat: isRepeat, isOwnProcess: processID == ProcessInfo.processInfo.processIdentifier,
                isRestartedByMacos: isRestartedByMacos,
                secondsSinceQuitRequest: request.flatMap { $0.processID == processID ? now() - $0.at : nil })
        }
        let withoutLookup = decide(false)
        // Only a press that would quit or kill needs to know whether macOS restarts the app.
        guard withoutLookup == .quit || withoutLookup == .kill else { return carryOut(withoutLookup, processID, willAct) }
        let executable = NSRunningApplication(processIdentifier: processID)?.executableURL?.path
        // Not on the queue for window commands: a hung app's commands hold its places there for seconds, and a
        // hung app is what the kill is for.
        Task {
            let isRestartedByMacos = await Task.detached(priority: .userInitiated) {
                executable.map(Self.launchdRestarts) ?? false
            }.value
            guard isStillSelected() else { return }
            carryOut(decide(isRestartedByMacos), processID, willAct)
        }
    }

    private func carryOut(_ action: QuitPolicy.Action, _ processID: pid_t, _ willAct: () -> Void) {
        switch action {
        case .nothing: break
        case .refuse: NSSound.beep()
        case .quitOwnProcess:
            _ = send(processID, false)
        case .quit:
            request = (processID, now())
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
