#if DEBUG
import AppKit
import Settings
import SettingsUI

/// Puts the real settings window on screen behind every other window, without making the app active, and
/// captures it. Shows what offscreen renders cannot: the sidebar's material and selection, the title bar.
/// Run through `scripts/probe-settings-window.sh`.
@MainActor
enum SettingsWindowProbe {
    struct Result: Encodable {
        var page = ""
        var pixelWidth = 0
        var pixelHeight = 0
        var path = ""
        var frontmostBefore = ""
        var frontmostAfter = ""
        var errors: [String] = []
    }

    static func run(page: SettingsPage, capturePath: String) async -> Result {
        var result = Result(page: page.rawValue, frontmostBefore: NSWorkspace.shared.frontmostApplication?.localizedName ?? "")
        let window = SettingsWindow()
        window.model.page = page
        window.model.version = "Version 0.1.0 (probe)"
        window.model.loginItem = .unavailable
        window.model.accessibility = .granted
        window.model.screenRecording = .granted
        // Key codes 123 and 124 are the left and right arrow keys.
        window.model.shortcutRows = [
            .init(id: "previous", title: "Move left a Space", shortcut: Shortcut(keyCode: 123, modifiers: [.control, .command])),
            .init(id: "next", title: "Move right a Space", shortcut: Shortcut(keyCode: 124, modifiers: [.control, .command])),
            .init(id: "settings", title: "Open Settings", shortcut: nil)
        ]
        let number = window.showAtBack()
        // The window server needs a moment to list a new window, and SwiftUI to finish its first layout.
        try? await Task.sleep(for: .milliseconds(700))
        do {
            if let bitmap = try await WindowCapture.image(where: { Int($0.windowID) == number }) {
                (result.pixelWidth, result.pixelHeight, result.path) = (bitmap.pixelsWide, bitmap.pixelsHigh, capturePath)
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: capturePath))
            } else {
                result.errors.append("ScreenCaptureKit does not list window \(number)")
            }
        } catch {
            result.errors.append("capture failed: \(error)")
        }
        result.frontmostAfter = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        return result
    }
}
#endif
