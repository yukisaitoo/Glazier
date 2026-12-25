import ApplicationServices
import PrivateAPI

// The private Accessibility calls are declared in C, in `PrivateAPI`.

/// for some reason, these constants are missing from ApplicationServices.HIServices.AXAttributeConstants
let kAXFullscreenAttribute = "AXFullScreen"
let kAXStatusLabelAttribute = "AXStatusLabel"

// Swift cannot call Apple's two functions of these names: see `PrivateAPI.h`.

@discardableResult
func GetProcessForPID(_ pid: pid_t, _ psn: UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus {
    ProcessSerialNumberForPID(pid, psn)
}

@discardableResult
func GetProcessInformation(_ psn: UnsafeMutablePointer<ProcessSerialNumber>, _ info: UnsafeMutablePointer<ProcessInfoRec>) -> OSErr {
    ProcessInformationForSerialNumber(psn, info)
}
