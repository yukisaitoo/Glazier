import Cocoa

/// Pure kernel for `AXUIElement.windowsIncludingKeyAndMain`: which attributes one batched AX read on an application
/// element must ask for, and how to fold the three answers into one list of window elements.
/// `WindowElementAcquisition` matches that list by wid and brute-forces only what is left.
///
/// Three attributes, because AppKit filters `kAXWindows` by Space, but not the other two:
/// docs/research/window-tracking-facts.md "An app lists the windows of the Spaces in front, and its key and main
/// window".
enum PublishedWindows {
    /// Asked for together, because `AXUIElementCopyMultipleAttributeValues` batches them into ONE round trip:
    /// the two unfiltered attributes cost no IPC over reading `kAXWindows` alone. Dropping either back out of
    /// this list silently gives up every other-Space window they were reaching.
    static let attributes = [kAXWindowsAttribute, kAXFocusedWindowAttribute, kAXMainWindowAttribute]

    /// `windows` is nil when the app did not answer that attribute, and can repeat an element (macOS bug:
    /// Mail at login returns duplicates). `focused` / `main` are nil for an app implementing neither, and are
    /// usually the same element as each other and as one of `windows`.
    ///
    /// **An empty `kAXWindows` is not an empty answer.** An app with every window on another Space answers
    /// `[]` there and still names its key window, so returning early on an empty array would throw away the
    /// only case this kernel exists for.
    static func merge<Element: Hashable>(windows: [Element]?, focused: Element?, main: Element?) -> [Element] {
        var seen = Set<Element>()
        var result = [Element]()
        for element in (windows ?? []) + [focused, main].compactMap({ $0 }) {
            guard seen.insert(element).inserted else { continue }
            result.append(element)
        }
        return result
    }
}
