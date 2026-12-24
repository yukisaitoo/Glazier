import Foundation

/// Detects whether a window is a "phantom": present in macOS APIs but not something the app means to show the user, so
/// Glazier shouldn't offer it. The two families (ordered out, alpha 0), who makes them and why each signal is trusted
/// as far as it is: docs/window-tracking/spaces-and-visibility.md "Phantom windows".
///
/// Pure kernel over the test-constructible `WindowState` + `ApplicationState` records.
enum PhantomWindowDetector {
    /// Synchronous, cheap, evaluated on every read (the derived `Window.isPhantom`). It sees the two exact facts, plus
    /// the latched CGS verdict fed in through `s.isPhantom` (`TrackedWindow.cgsPhantomLatch`, set by
    /// `WindowEventReducer` from `cgsVerdict`). It never clears that latch for a window that holds a Space: a hidden
    /// Electron window keeps its Space, and clearing here would undo `cgsVerdict` on every show. The tab exemption is
    /// not decided here: its one caller, `TrackedWindow.isPhantom`, owns it and passes `storedWindowState`, whose
    /// `isTabbed` is always false.
    static func syncVerdict(_ s: WindowState, _ app: ApplicationState,
                            isOrderedIn: Bool, alpha: Float) -> Bool {
        // Exact, and the only signal for this family: AX cannot see an alpha-0 window as anything unusual.
        if alpha == 0 { return true }
        // Exact, and the reason the Space-based inference below cannot hide a live window: whatever
        // CGS says about its Spaces, a window the WindowServer is still showing on screen is not a phantom.
        if isOrderedIn { return false }
        return s.isPhantom || (s.spaceIds.isEmpty && !s.isMinimized && !app.isHidden)
    }

    /// Authoritative: the reducer's `.cgsWindowListsRead` runs it with the two CGS lists that
    /// `Applications.refreshWindowsViaWindowServer` fetches over every Space, and latches the answer. Owns the full
    /// verdict, including clearing. The first rule that matches wins.
    ///
    /// The two CGS lists are NOT redundant with the WindowServer bits. `inAllList` answers whether CGS has any record
    /// of the wid at all. `inVisibleList` only ever CLEARS a window: it corrects the ordered-in bit for a window whose
    /// Space becomes current again without an event.
    static func cgsVerdict(_ s: WindowState, _ app: ApplicationState,
                           inVisibleList: Bool, inAllList: Bool, isOrderedIn: Bool, alpha: Float,
                           visibleSpaceIds: [UInt64]) -> Bool {
        // Windows CGS may legitimately list in no Space: an inactive tab, a minimized window, a hidden app's window.
        // They must be cleared BEFORE anything else, else "absent from every Space" flags them phantom.
        if s.isTabbed || s.isMinimized || app.isHidden { return false }
        // CGS dropped the wid from every Space AND every list: gone, whatever anything else says.
        if !inAllList { return true }
        if alpha == 0 { return true }
        // On screen by either account: the WindowServer's own bit, or CGS listing it as visible.
        if isOrderedIn || inVisibleList { return false }
        // Ordered out, and legitimately so: the window is parked on a Space that is not on screen.
        if !s.spaceIds.isEmpty && !s.spaceIds.contains(where: { visibleSpaceIds.contains($0) }) { return false }
        // Ordered out with no reason to be: the `orderOut:` / `show:false` family.
        return true
    }
}
