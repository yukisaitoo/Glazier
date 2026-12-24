import AppKit
@testable import AppShell
import Testing
import TestSupport

/// The menu bar glyph, enlarged.
@MainActor
@Suite struct MenuBarGlyphRenderGallery {
    @Test(.enabled(if: RenderFolder.isGiven))
    func writeGlyphRenders() throws {
        try RenderFolder.write("menu-bar-glyph") { appearance in
            let view = NSImageView(image: MenuBarGlyph.image)
            view.imageScaling = .scaleProportionallyUpOrDown
            return OffscreenRenderer.render(view, size: CGSize(width: 90, height: 90), appearance: appearance)
        }
    }
}
