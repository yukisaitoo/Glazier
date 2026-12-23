import CoreGraphics

/// Which fresh pictures a Dock preview is still waiting for before it shows an app's windows.
struct PictureWait: Equatable {
    private var awaited: Set<CGWindowID>?
    /// Counts the waits, so that the time limit of one that is over leaves the next alone.
    private(set) var number = 0

    var isOn: Bool { awaited != nil }

    /// Starts over, waiting for the pictures of these windows.
    mutating func begin(_ windowIDs: Set<CGWindowID>) {
        awaited = windowIDs
        number += 1
    }

    /// A picture has landed. True when it was the last one waited for.
    mutating func landed(_ windowID: CGWindowID) -> Bool {
        guard awaited?.remove(windowID) != nil else { return false }
        return awaited?.isEmpty == true
    }

    mutating func end() {
        awaited = nil
    }
}
