import Cocoa

/// Pure decision kernel for the searches by element id. `_AXUIElementGetWindow` returns the CONTAINING window's id for
/// a window's descendants too, and those often sit at a LOWER AXUIElementID than the window itself, so a scan that
/// stops at the first wid match hands admission a button or an outline, and the window vanishes from the switcher.
///
/// Gate on ROLE, not subrole: a real window's subrole is judged downstream by `WindowAdmissionResolver`, and filtering
/// by it here would drop apps with nonstandard trees. The caller reads the wid first, which is cheap, so the role read
/// costs IPC only on the elements of a requested window.
enum BruteForceWindowMatch {
    /// True iff `candidate` is the target's root window element: it owns the target wid AND its role is `AXWindow`.
    /// Both production callers have already matched the wid and pass it twice, so for them the role half is the whole
    /// check.
    static func isTargetWindowRoot(candidateWid: CGWindowID?, candidateRole: String?, targetWid: CGWindowID) -> Bool {
        candidateWid == targetWid && candidateRole == kAXWindowRole
    }
}
