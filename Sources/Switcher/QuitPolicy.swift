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
    /// - Only a press that asks for force kills. An ordinary one asks, however often it is made.
    static func action(isForced: Bool, isOwnProcess: Bool, isFinder: Bool) -> Action {
        guard !isOwnProcess else { return .quitOwnProcess }
        guard !isFinder else { return .refuse }
        return isForced ? .kill : .quit
    }
}
