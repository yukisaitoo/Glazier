#if DEBUG
import ApplicationServices
import CoreGraphics

/// Reports which permissions this build holds. With `request`, also asks macOS to show its prompts.
@MainActor
enum PermissionProbe {
    struct Result: Encodable {
        let accessibility: Bool
        let screenRecording: Bool
    }

    static func run(request: Bool) -> Result {
        guard request else { return Result(accessibility: AXIsProcessTrusted(), screenRecording: CGPreflightScreenCaptureAccess()) }
        // The literal is the value of kAXTrustedCheckOptionPrompt, which Swift 6 rejects as shared mutable state.
        let accessibility = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        return Result(accessibility: accessibility, screenRecording: CGRequestScreenCaptureAccess())
    }
}
#endif
