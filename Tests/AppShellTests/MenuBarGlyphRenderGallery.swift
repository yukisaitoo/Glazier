import AppKit
@testable import AppShell
import Foundation
import Testing
import TestSupport

/// Writes the menu bar glyph, enlarged, as PNGs for visual review. Run it through `scripts/render.sh <dir>`.
/// Without GLAZIER_RENDER_DIR it does nothing.
@MainActor
@Suite struct MenuBarGlyphRenderGallery {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeGlyphRenders() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let view = NSImageView(image: MenuBarGlyph.image)
            view.imageScaling = .scaleProportionallyUpOrDown
            let bitmap = try #require(OffscreenRenderer.render(view, size: CGSize(width: 90, height: 90), appearance: appearance))
            try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("menu-bar-glyph-\(suffix).png"))
        }
    }
}
