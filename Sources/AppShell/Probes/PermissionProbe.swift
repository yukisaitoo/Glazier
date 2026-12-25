#if DEBUG
import ApplicationServices
import CoreGraphics
import Permissions
import PrivateAPI

/// Reports which permissions this build holds, each read every way the app can read it, so the ways can be
/// compared.
@MainActor
enum PermissionProbe {
    struct Result: Encodable {
        /// The public calls.
        let accessibility: Bool
        let accessibilityForEveryApp: Bool
        let screenRecording: Bool
        /// What `PermissionTracker` reports, which is what the app acts on.
        let trackedAccessibility: String
        let trackedScreenRecording: String
        /// The private calls' raw answers. -1 means the symbol is missing.
        let tccCheckAccessibility: Int32
        let tccPreflightAccessibility: Int32
        let tccPreflightScreenRecording: Int32
    }

    static func run() async -> Result {
        let tracker = PermissionTracker()
        await withCheckedContinuation { continuation in
            tracker.onReading = {
                tracker.onReading = {}
                continuation.resume()
            }
            tracker.checkSoon()
        }
        return Result(
            accessibility: AXIsProcessTrusted(), accessibilityForEveryApp: AxIsTrustedForEveryApp(false),
            screenRecording: CGPreflightScreenCaptureAccess(),
            trackedAccessibility: String(describing: tracker.accessibility),
            trackedScreenRecording: String(describing: tracker.screenRecording),
            tccCheckAccessibility: TccCheckOwnAccess("kTCCServiceAccessibility" as CFString),
            tccPreflightAccessibility: TccPreflight("kTCCServiceAccessibility" as CFString),
            tccPreflightScreenRecording: TccPreflight("kTCCServiceScreenCapture" as CFString)
        )
    }
}
#endif
