import CoreGraphics

/// What the switcher or a Dock preview is still waiting for before it shows its windows.
struct PreviewWait: Equatable {
    enum Item: Hashable {
        /// A fresh picture of this window.
        case picture(CGWindowID)
        /// The icon of the app with this process ID.
        case icon(pid_t)
    }

    private var awaited: Set<Item>?
    /// Counts the waits, so that the time limit of one that is over leaves the next alone.
    private(set) var number = 0

    var isOn: Bool { awaited != nil }
    /// How many of the pictures waited for have not landed.
    var missingPictures: Int {
        awaited?.count { if case .picture = $0 { true } else { false } } ?? 0
    }

    /// Starts over, waiting for these.
    mutating func begin(_ items: Set<Item>) {
        awaited = items
        number += 1
    }

    /// Something has landed. True when it was the last thing waited for.
    mutating func landed(_ item: Item) -> Bool {
        guard awaited?.remove(item) != nil else { return false }
        return awaited?.isEmpty == true
    }

    mutating func end() {
        awaited = nil
    }
}
