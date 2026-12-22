import DesktopModel

/// Whether picking a window first takes its display straight to the window's Space, and to which.
public enum SpaceJumpResolver {
    public struct Jump: Equatable, Sendable {
        /// The window server's name for the display the Space is on.
        public let displayIdentifier: String
        public let space: UInt64
        /// That display's other Spaces: the switch hides them.
        public let otherSpaces: [UInt64]
        /// The Space's position from the left, starting at 0.
        public let index: Int
        /// How many Spaces from the one the display shows, negative to the left.
        public let distance: Int

        public init(displayIdentifier: String, space: UInt64, otherSpaces: [UInt64], index: Int, distance: Int) {
            self.displayIdentifier = displayIdentifier
            self.space = space
            self.otherSpaces = otherSpaces
            self.index = index
            self.distance = distance
        }
    }

    /// Nil when the window is to be focused with no jump first: its Space is showing, the user has the quick
    /// slide on or the jump off, Mission Control or another of its gestures is up, or macOS decides where the
    /// window comes back to (minimised, or of a hidden app). Nil too for a window that is not on exactly one
    /// Space, and when the Space or the one being left belongs to a full screen window.
    public static func jump(
        to window: DesktopWindow, rows: [DesktopSpaceRow], settings: SpaceSettings, isGestureUp: Bool
    ) -> Jump? {
        guard settings.jumpsToPickedWindow, !settings.isSmooth, !isGestureUp, !window.isMinimized, !window.isOfHiddenApp,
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
