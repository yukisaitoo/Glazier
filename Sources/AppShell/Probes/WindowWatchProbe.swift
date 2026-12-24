#if DEBUG
import AppKit
import ScreenCaptureKit

/// Watches one window of another running app for a while and keeps a picture each time what the window draws
/// changes. The pictures are of the window alone, at full size, whatever is in front of it and wherever Mission
/// Control has put it, so they show what the app drew and not what the screen showed.
/// See docs/research/testing-facts.md "A window can be captured while it is behind other windows".
@MainActor
enum WindowWatchProbe {
    struct Result: Encodable {
        var window = ""
        var captures = 0
        /// One entry per change: the milliseconds since the watch began, and the picture's path.
        var changes: [String] = []
        var errors: [String] = []
    }

    /// Watches the largest ordinary window of the app with this bundle ID. Never a window of this process, which
    /// has the app's bundle ID.
    static func run(bundleID: String, seconds: Int, folder: URL) async -> Result {
        var result = Result()
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let ownProcess = ProcessInfo.processInfo.processIdentifier
            let ofTheApp = content.windows.filter { window in
                guard let owner = window.owningApplication, owner.processID != ownProcess else { return false }
                return owner.bundleIdentifier == bundleID && window.windowLayer == 0
            }
            guard let window = ofTheApp.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
                result.errors.append("\(bundleID) has no window on screen")
                return result
            }
            result.window = "\(window.title ?? "untitled") \(Int(window.frame.width))x\(Int(window.frame.height))"
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let start = ContinuousClock.now
            var last = Data()
            while ContinuousClock.now - start < .seconds(seconds) {
                let elapsed = ContinuousClock.now - start
                let bitmap = try await WindowCapture.image(of: window)
                result.captures += 1
                guard let pixels = bitmap.representation(using: .png, properties: [:]), pixels != last else { continue }
                last = pixels
                let milliseconds = Int(elapsed.components.seconds) * 1000 + Int(elapsed.components.attoseconds / 1_000_000_000_000_000)
                let file = folder.appendingPathComponent(String(format: "watch-%05d.png", milliseconds))
                try pixels.write(to: file)
                result.changes.append("\(milliseconds) ms: \(file.lastPathComponent)")
            }
        } catch {
            result.errors.append("\(error)")
        }
        return result
    }
}
#endif
