import DesktopModel

/// Whether picking a window first takes its display straight to the window's Space, and to which.
enum SpaceJumpResolver {
    struct Jump: Equatable, Sendable {
        /// The window server's name for the display the Space is on.
        let displayIdentifier: String
        let space: UInt64
        /// That display's other Spaces: the switch hides them.
        let otherSpaces: [UInt64]
        /// The Space's position from the left, starting at 0.
        let index: Int
        /// How many Spaces from the one the display shows, negative to the left.
        let distance: Int
    }

    /// Nil when the window is to be focused with no jump first: its Space is showing, Mission Control
    /// or another of its gestures is up, or macOS decides where the window comes back to (minimised, or of a hidden
    /// app). Nil too for a window that is not on exactly one Space, and when the Space or the one being left belongs to
    /// a full screen window.
    static func jump(to window: DesktopWindow, rows: [DesktopSpaceRow], isGestureUp: Bool) -> Jump? {
        guard !isGestureUp, !window.isMinimized, !window.isOfHiddenApp,
            window.spaceIDs.count == 1, let space = window.spaceIDs.first,
            let row = rows.first(where: { $0.spaces.contains { $0.id == space } }), row.current != space,
            let index = row.spaces.firstIndex(where: { $0.id == space }),
            let currentIndex = row.spaces.firstIndex(where: { $0.id == row.current }),
            row.spaces[index].isDesktop, row.spaces[currentIndex].isDesktop else { return nil }
        return Jump(
            displayIdentifier: row.displayIdentifier, space: space, otherSpaces: row.spaces.map(\.id).filter { $0 != space },
            index: index, distance: index - currentIndex)
    }
}
