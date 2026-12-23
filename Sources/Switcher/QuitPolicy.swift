import Foundation

/// What the quit and force quit keys do to the selected tile's app.
enum QuitPolicy {
    enum Action: Equatable {
        case quitOwnProcess
        /// Beep and leave the app alone.
        case refuse
        /// An ordinary quit request, the one the app's own Quit menu item sends: the app may ask to save or to
        /// confirm, and may stay open.
        case quit
        /// The app gets no chance to save or to refuse.
        case kill
    }

    /// In this order:
    /// - This app itself quits the normal way: a kill skips `applicationWillTerminate`, which gives Command Tab
    ///   back to macOS.
    /// - An app macOS restarts (`restartsAfterKill`) is refused: it only disappears and comes back.
    /// - Only a press that asks for force kills. An ordinary one asks, however often it is made.
    static func action(isForced: Bool, isOwnProcess: Bool, isRestartedByMacos: Bool) -> Action {
        guard !isOwnProcess else { return .quitOwnProcess }
        guard !isRestartedByMacos else { return .refuse }
        return isForced ? .kill : .quit
    }

    /// Whether `job`, one launchd job file (`launchd.plist(5)`), makes launchd start `executablePath` again
    /// after a kill. launchd restarts a job's program after every exit when `KeepAlive` is true, and after
    /// every exit that isn't a clean one when `KeepAlive` is a dictionary whose `SuccessfulExit` is false; a
    /// kill is never a clean exit. Finder is such a job: killed, it is back a second later with its windows.
    /// The other `KeepAlive` conditions (`PathState`, `Crashed`) don't count.
    static func restartsAfterKill(_ job: [String: Any], executablePath: String) -> Bool {
        guard (job["Program"] as? String ?? (job["ProgramArguments"] as? [String])?.first) == executablePath else { return false }
        if let always = job["KeepAlive"] as? Bool { return always }
        return (job["KeepAlive"] as? [String: Any])?["SuccessfulExit"] as? Bool == false
    }
}
