#if DEBUG
import AppKit
import SettingsUI

/// Puts the real settings window on screen behind every other window, without making the app active, and
/// captures it. Shows what offscreen renders cannot: the sidebar, the title bar, the window's shape. The window is
/// not the one in use, so macOS draws it as a background window: switches that are on are grey and the title is dim.
/// See docs/research/testing-facts.md "A window at the back is drawn as a background window".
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
    static func run(page: SettingsPage, capturePath: String, untilOwnerIsBack: Bool) async -> Result {
        var result = Result(page: page.rawValue, frontmostBefore: SystemReading.frontmostApp())
        let window = SettingsWindow()
        PreviewState().show(in: window.model)
        window.model.page = page
        let number = window.showAtBack()
        ProbeRun.current.windowIsUp(untilOwnerIsBack: untilOwnerIsBack)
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
        result.frontmostAfter = SystemReading.frontmostApp()
        return result
    }

    /// Every page, light and dark, as `window-<page>-<appearance>.png`, with `windows.tsv`
    /// listing them for the gallery. Run through `scripts/gallery.sh --captures`.
    static func captureEveryPage(into folder: URL, untilOwnerIsBack: Bool) async -> CapturesResult {
        var result = CapturesResult(frontmostBefore: SystemReading.frontmostApp())
        let window = SettingsWindow()
        PreviewState().show(in: window.model)
        let number = window.showAtBack()
        ProbeRun.current.windowIsUp(untilOwnerIsBack: untilOwnerIsBack)
        var captured: [SettingsPage] = []
        for page in SettingsPage.allCases where !ProbeRun.current.ownerIsBack {
            let errorsBefore = result.errors.count
            window.model.page = page
            // Right after a page change, a capture shows the row chosen before still in bold. A change of appearance
            // makes the whole window draw again, so the page starts in the appearance that is not captured first.
            // See docs/research/testing-facts.md "A capture right after a change of page can show the old sidebar row in bold".
            window.window?.appearance = NSAppearance(named: .darkAqua)
            try? await Task.sleep(for: .milliseconds(200))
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
            if result.errors.count == errorsBefore { captured.append(page) }
        }
        let list = captured.map { "window-\($0.rawValue)\t\($0.title)\n" }.joined()
        do { try list.write(to: folder.appendingPathComponent("windows.tsv"), atomically: true, encoding: .utf8) } catch {
            result.errors.append("\(error)")
        }
        result.frontmostAfter = SystemReading.frontmostApp()
        return result
    }

    private struct NotListed: Error, CustomStringConvertible {
        let number: Int
        var description: String { "ScreenCaptureKit does not list window \(number)" }
    }

    private static func capture(_ number: Int) async throws -> NSBitmapImageRep {
        // SwiftUI needs a moment to finish drawing a page or an appearance: done when two captures are the same. The
        // window server needs one too, to list a new window.
        // See docs/research/testing-facts.md "The window server needs a moment to list a new window".
        var last: NSBitmapImageRep?
        for _ in 0..<12 where !ProbeRun.current.ownerIsBack {
            try? await Task.sleep(for: .milliseconds(120))
            guard let bitmap = try await WindowCapture.image(where: { Int($0.windowID) == number }) else { continue }
            if let last, last.showsTheSame(as: bitmap) { return bitmap }
            last = bitmap
        }
        guard let last else { throw NotListed(number: number) }
        return last
    }
}

extension NSBitmapImageRep {
    fileprivate func showsTheSame(as other: NSBitmapImageRep) -> Bool {
        guard bytesPerPlane == other.bytesPerPlane, let own = bitmapData, let theirs = other.bitmapData else { return false }
        return memcmp(own, theirs, bytesPerPlane) == 0
    }
}
#endif
