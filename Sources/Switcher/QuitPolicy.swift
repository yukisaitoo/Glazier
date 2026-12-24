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
    /// - Finder is refused: macOS starts it again after a kill, and after an ordinary quit the desktop's icons are gone
    ///   until the user opens it again.
    /// - An app macOS starts again after such an exit (`restarts`) is refused: it only disappears and comes back.
    /// - Only a press that asks for force kills. An ordinary one asks, however often it is made.
    static func action(isForced: Bool, isOwnProcess: Bool, isFinder: Bool, isRestartedByMacos: Bool) -> Action {
        guard !isOwnProcess else { return .quitOwnProcess }
        guard !isFinder, !isRestartedByMacos else { return .refuse }
        return isForced ? .kill : .quit
    }

    /// Whether `job`, one launchd job file (`launchd.plist(5)`), makes launchd start `executablePath` again
    /// after a kill, or after an ordinary quit. launchd restarts a job's program after every exit when `KeepAlive` is
    /// true. When it is a dictionary, `SuccessfulExit` says after which: false for every exit that isn't a clean one,
    /// true for a clean one. A quit is taken for a clean exit, and a kill never is one.
    /// The other `KeepAlive` conditions (`PathState`, `Crashed`) don't count.
    static func restarts(_ job: [String: Any], executablePath: String, afterKill: Bool) -> Bool {
        guard (job["Program"] as? String ?? (job["ProgramArguments"] as? [String])?.first) == executablePath else { return false }
        if let always = job["KeepAlive"] as? Bool { return always }
        return (job["KeepAlive"] as? [String: Any])?["SuccessfulExit"] as? Bool == !afterKill
    }
}
