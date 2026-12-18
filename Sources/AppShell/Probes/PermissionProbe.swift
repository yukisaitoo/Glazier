#if DEBUG
import ApplicationServices
import CoreGraphics
import Permissions
import PrivateAPI
import Settings

/// Reports which permissions this build holds, each read every way the app can read it, so the ways can be
/// compared. With `request`, also asks macOS to show its prompts.
@MainActor
enum PermissionProbe {
    struct Result: Encodable {
        /// The public calls.
        let accessibility: Bool
        let screenRecording: Bool
        /// What `PermissionTracker` reports, which is what the app acts on.
        let trackedAccessibility: String
        let trackedScreenRecording: String
        /// The private calls' raw answers. -1 means the symbol is missing.
        let tccCheckAccessibility: Int32
        let tccPreflightAccessibility: Int32
        let tccPreflightScreenRecording: Int32
    }

    static func run(request: Bool) async -> Result {
        // The literal is the value of kAXTrustedCheckOptionPrompt, which Swift 6 rejects as shared mutable state.
        let prompt = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let accessibility = request ? AXIsProcessTrustedWithOptions(prompt) : AXIsProcessTrusted()
        let screenRecording = request ? CGRequestScreenCaptureAccess() : CGPreflightScreenCaptureAccess()
        let tracker = PermissionTracker(settings: SettingsStore(defaults: .standard))
        await withCheckedContinuation { continuation in
            tracker.onReading = {
                tracker.onReading = {}
                continuation.resume()
            }
            tracker.checkSoon()
        }
        return Result(
            accessibility: accessibility, screenRecording: screenRecording,
            trackedAccessibility: String(describing: tracker.accessibility),
            trackedScreenRecording: String(describing: tracker.screenRecording),
            tccCheckAccessibility: TccCheckOwnAccess("kTCCServiceAccessibility" as CFString),
            tccPreflightAccessibility: TccPreflight("kTCCServiceAccessibility" as CFString),
            tccPreflightScreenRecording: TccPreflight("kTCCServiceScreenCapture" as CFString)
        )
    }
}
#endif
