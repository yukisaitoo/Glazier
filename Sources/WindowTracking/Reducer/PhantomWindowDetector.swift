import Foundation

/// Detects whether a window is a "phantom": present in macOS APIs but not something to show the user. Three families
/// (ordered out by its app, alpha 0, a background tab), who makes them and why each signal is trusted as far as it is:
/// docs/window-tracking/spaces-and-visibility.md "Phantom windows".
enum PhantomWindowDetector {
    /// Synchronous, cheap, evaluated on every read (`TrackedWindow.isPhantom`). It sees the exact facts, plus the latched
    /// CGS verdict (`TrackedWindow.cgsPhantomLatch`, set by `WindowEventReducer` from `cgsVerdict`). It never clears that
    /// latch for a window that holds a Space: a hidden Electron window keeps its Space, and clearing here would undo
    /// `cgsVerdict` on every show.
    static func isPhantom(_ window: TrackedWindow) -> Bool {
        // Exact, and the only signal for this family: AX cannot see an alpha-0 window as anything unusual.
        if window.alpha == 0 { return true }
        // Exact, and the reason the Space-based inference below cannot hide a live window: whatever
        // CGS says about its Spaces, a window the WindowServer is still showing on screen is not a phantom.
        if window.isOrderedIn { return false }
        // On no Space: a background tab. A minimized window and one of a hidden app keep their Space, so there is no
        // exception for them, and must be none: their background tabs would each be listed as a window. See
        // docs/window-tracking/tabs.md "The rule".
        return window.cgsPhantomLatch || window.spaceIds.isEmpty
    }

    /// Authoritative: the reducer's `.cgsWindowListsRead` runs it with the two CGS lists that
    /// `WindowDiscovery.refreshWindowsViaWindowServer` fetches over every Space, and latches the answer. Owns the full
    /// verdict, including clearing. The first rule that matches wins.
    ///
    /// The two CGS lists are NOT redundant with the WindowServer bits. `inAllList` answers whether CGS has any record
    /// of the wid at all. `inVisibleList` only ever CLEARS a window: it corrects the ordered-in bit for a window whose
    /// Space becomes current again without an event.
    static func cgsVerdict(_ window: TrackedWindow, appIsHidden: Bool, inVisibleList: Bool, inAllList: Bool,
                           visibleSpaceIds: [UInt64]) -> Bool {
        // Ordered out, and legitimately so.
        if window.isMinimized || appIsHidden { return false }
        // CGS dropped the wid from every Space AND every list: gone, whatever anything else says.
        if !inAllList { return true }
        if window.alpha == 0 { return true }
        // On screen by either account: the WindowServer's own bit, or CGS listing it as visible.
        if window.isOrderedIn || inVisibleList { return false }
        // Ordered out, and legitimately so: the window is parked on a Space that is not on screen.
        if !window.spaceIds.isEmpty && !window.spaceIds.contains(where: { visibleSpaceIds.contains($0) }) { return false }
        // Ordered out with no reason to be: the `orderOut:` / `show:false` family.
        return true
    }
}
