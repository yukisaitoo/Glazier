import Foundation
import PrivateAPI

/// One display's Spaces, as the window server lists them at the moment of asking.
public struct DesktopSpaceRow: Sendable, Equatable {
    public struct Space: Sendable, Equatable {
        public let id: UInt64
        /// False for the Space a full screen window makes for itself.
        public let isDesktop: Bool

        public init(id: UInt64, isDesktop: Bool = true) {
            self.id = id
            self.isDesktop = isDesktop
        }
    }

    /// The window server's name for the display: a UUID, or "Main" while the displays share one set of Spaces.
    public let displayIdentifier: String
    /// From left to right, as Mission Control shows them.
    public let spaces: [Space]
    /// The Space the display is showing.
    public let current: UInt64

    public init(displayIdentifier: String, spaces: [Space], current: UInt64) {
        self.displayIdentifier = displayIdentifier
        self.spaces = spaces
        self.current = current
    }

    /// One entry of the window server's list. Nil for an entry with no identifier or no current Space. A Space
    /// with no ID is left out.
    /// See docs/research/spaces.md "The Space list is an array of per-display dictionaries".
    init?(_ display: [String: Any]) {
        guard let identifier = display["Display Identifier"] as? String,
            let current = Self.id(of: display["Current Space"]) else { return nil }
        let listed = (display["Spaces"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        self.init(
            displayIdentifier: identifier,
            spaces: listed.compactMap { space in
                Self.id(of: space).map { Space(id: $0, isDesktop: (space["type"] as? NSNumber)?.intValue == 0) }
            },
            current: current)
    }

    private static func id(of space: Any?) -> UInt64? {
        ((space as? [String: Any])?["id64"] as? NSNumber)?.uint64Value
    }

    /// Every display's row, read now: one round trip to the window server.
    static func all() -> [DesktopSpaceRow] {
        guard SpaceCallsAreAvailable() else { return [] }
        return (CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []).compactMap(DesktopSpaceRow.init)
    }
}
