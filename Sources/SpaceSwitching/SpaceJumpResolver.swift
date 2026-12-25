import DesktopModel

/// Whether picking a window first takes its display to the window's Space, and what to do each time the Space changes
/// on the way there.
enum SpaceJumpResolver {
    /// What is left of the way to a window's Space. It is gone one Space at a time.
    struct Jump: Equatable, Sendable {
        /// The window server's name for the display the Space is on.
        let displayIdentifier: String
        let space: UInt64
        /// The Space the display shows now.
        let current: UInt64
        /// The position of `space` from the left, starting at 0.
        let index: Int
        /// How many Spaces from `current`, negative to the left. Never 0.
        let distance: Int
    }

    enum Next: Equatable, Sendable {
        case arrived
        /// The display still shows the Space the last step was made from: the change was another display's.
        case wait
        case step(Jump)
        /// The display went somewhere that is no nearer, or the way there is no longer one to jump.
        case giveUp
    }

    /// Nil when the window is to be focused with no jump first: its Space is showing, Mission Control
    /// or another of its gestures is up, or macOS decides where the window comes back to (minimised, or of a hidden
    /// app). Nil too for a window that is not on exactly one Space, for one on another display than the pointer, which is
    /// the one a step moves, and when the Space, the one being left or one in between belongs to a full screen window.
    static func jump(to window: DesktopWindow, rows: [DesktopSpaceRow], pointerDisplay: String?, isGestureUp: Bool) -> Jump? {
        guard !isGestureUp, !window.isMinimized, !window.isOfHiddenApp,
            window.spaceIDs.count == 1, let space = window.spaceIDs.first,
            let row = rows.first(where: { $0.spaces.contains { $0.id == space } }) else { return nil }
        return way(to: space, on: row, rows: rows, pointerDisplay: pointerDisplay)
    }

    /// Each step has to leave less of the way than there was, so a jump ends, and never runs past the last Space.
    static func next(after jump: Jump, rows: [DesktopSpaceRow], pointerDisplay: String?) -> Next {
        guard let row = rows.first(where: { $0.displayIdentifier == jump.displayIdentifier }) else { return .giveUp }
        if row.current == jump.space { return .arrived }
        if row.current == jump.current { return .wait }
        guard let rest = way(to: jump.space, on: row, rows: rows, pointerDisplay: pointerDisplay),
            abs(rest.distance) < abs(jump.distance) else { return .giveUp }
        return .step(rest)
    }

    private static func way(to space: UInt64, on row: DesktopSpaceRow, rows: [DesktopSpaceRow], pointerDisplay: String?) -> Jump? {
        // A single row can be called "Main", which is no display's own name.
        guard rows.count == 1 || row.displayIdentifier == pointerDisplay, row.current != space,
            let index = row.spaces.firstIndex(where: { $0.id == space }),
            let currentIndex = row.spaces.firstIndex(where: { $0.id == row.current }),
            row.spaces[min(index, currentIndex)...max(index, currentIndex)].allSatisfy(\.isDesktop) else { return nil }
        return Jump(
            displayIdentifier: row.displayIdentifier, space: space, current: row.current, index: index,
            distance: index - currentIndex)
    }
}
