#if DEBUG
import AppKit
import SettingsUI

/// Puts the real settings window on screen behind every other window, without making the app active, and
/// captures it. Shows what offscreen renders cannot: the sidebar, the title bar, the window's shape. The window is
/// not the one in use, so macOS draws it as a background window: switches that are on are grey and the title is dim.
/// See docs/research/live-testing.md "A window at the back is drawn as a background window".
@MainActor
enum SettingsWindowProbe {
    struct Result: Encodable {
        var page = ""
        var pixelWidth = 0
        var pixelHeight = 0
        var path = ""
        /// The window's layers as text. See `LayerOutline`.
        var layersPath = ""
        var frontmostBefore = ""
        var frontmostAfter = ""
        var errors: [String] = []
    }

    struct CapturesResult: Encodable {
        var paths: [String] = []
        var frontmostBefore = ""
        var frontmostAfter = ""
        var errors: [String] = []
    }

    /// One page as the app lists it, on the preview's made-up data. Run through `scripts/probe-settings-window.sh`.
    static func run(page: SettingsPage, capturePath: String) async -> Result {
        var result = Result(page: page.rawValue, frontmostBefore: frontmostApp)
        let window = SettingsWindow()
        PreviewState().show(in: window.model)
        window.model.page = page
        let number = window.showAtBack()
        do {
            let bitmap = try await capture(number)
            (result.pixelWidth, result.pixelHeight, result.path) = (bitmap.pixelsWide, bitmap.pixelsHigh, capturePath)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: capturePath))
        } catch {
            result.errors.append("\(error)")
        }
        if let shown = window.window {
            result.layersPath = capturePath + ".layers.txt"
            do { try LayerOutline.text(of: shown).write(toFile: result.layersPath, atomically: true, encoding: .utf8) } catch {
                result.errors.append("\(error)")
            }
        }
        result.frontmostAfter = frontmostApp
        return result
    }

    /// Every page, sketches included, light and dark, as `window-<page>-<appearance>.png`, with `windows.tsv`
    /// listing them for the gallery. Run through `scripts/gallery.sh --captures`.
    static func captureEveryPage(into folder: URL) async -> CapturesResult {
        var result = CapturesResult(frontmostBefore: frontmostApp)
        let window = SettingsWindow()
        PreviewState().show(in: window.model)
        window.model.showsSketchPages = true
        let number = window.showAtBack()
        for page in SettingsPage.allCases {
            window.model.page = page
            // Right after a page change, a capture shows the row chosen before still in bold. A change of appearance
            // makes the whole window draw again, so the page starts in the appearance that is not captured first.
            window.window?.appearance = NSAppearance(named: .darkAqua)
            try? await Task.sleep(for: .milliseconds(300))
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                window.window?.appearance = NSAppearance(named: appearance)
                let file = folder.appendingPathComponent("window-\(page.rawValue)-\(suffix).png")
                do {
                    try await capture(number).representation(using: .png, properties: [:])?.write(to: file)
                    result.paths.append(file.path)
                } catch {
                    result.errors.append("\(page.rawValue) \(suffix): \(error)")
                }
            }
        }
        let list = SettingsPage.allCases.map { "window-\($0.rawValue)\t\($0.title)\n" }.joined()
        do { try list.write(to: folder.appendingPathComponent("windows.tsv"), atomically: true, encoding: .utf8) } catch {
            result.errors.append("\(error)")
        }
        result.frontmostAfter = frontmostApp
        return result
    }

    private struct NotListed: Error, CustomStringConvertible {
        let number: Int
        var description: String { "ScreenCaptureKit does not list window \(number)" }
    }

    private static func capture(_ number: Int) async throws -> NSBitmapImageRep {
        // The window server needs a moment to list a new window, and SwiftUI to finish drawing a page or an appearance.
        try? await Task.sleep(for: .milliseconds(700))
        guard let bitmap = try await WindowCapture.image(where: { Int($0.windowID) == number }) else { throw NotListed(number: number) }
        return bitmap
    }

    private static var frontmostApp: String {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
    }
}
#endif
