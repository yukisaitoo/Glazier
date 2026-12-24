import CoreGraphics
import PrivateAPI

// The private window server calls themselves are declared in C, in `PrivateAPI`. What is here is the Swift
// that goes with them.

/// This process's connection to the window server, read once.
let CGS_CONNECTION = CGSMainConnectionID()

/// Only the bits we pass.
struct CGSCopyWindowsOptions: OptionSet {
    let rawValue: UInt32
    static let invisible1 = CGSCopyWindowsOptions(rawValue: UInt32(kCGSCopyWindowsInvisible1))
    static let screenSaverLevel1000 = CGSCopyWindowsOptions(rawValue: UInt32(kCGSCopyWindowsScreenSaverLevel))
    static let invisible2 = CGSCopyWindowsOptions(rawValue: UInt32(kCGSCopyWindowsInvisible2))
}

/// Makes the window key without aiming at its content. Both coordinate fields must stay outside
/// content, and the down must have a matching up so clients such as SDL do not keep
/// a pending focus click that suppresses mouse confinement. See docs/research/window-tracking-facts.md.
func makeKeyWindow(_ psn: inout ProcessSerialNumber, _ wid: CGWindowID) {
    WindowFocusEvent.post(windowId: wid) { bytes in
        SLPSPostEventRecordTo(&psn, bytes)
    }
}
