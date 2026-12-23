import AppKit
import DesktopModel
@testable import Switcher
import Testing
import TestSupport

/// Writes the switcher with the pointer on a tile, and on one of its buttons, as PNGs for visual review: states no
/// `PreviewScenario` can be put into. Run it through `scripts/render.sh <dir>`. Without GLAZIER_RENDER_DIR it does
/// nothing.
@MainActor
@Suite struct SwitcherHoverRenderGallery {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeHoverRenders() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for (state, button) in [("tile", nil), ("button", .close)] as [(String, DesktopWindow.Command?)] {
                let view = try #require(SwitcherSample.view(
                    windows: 7, selected: 1, size: .medium, displaySize: CGSize(width: 1680, height: 1050),
                    isDark: appearance == .darkAqua, pictures: .captured) as? TileGridView)
                view.hover(3, button: button)
                let bitmap = try #require(OffscreenRenderer.render(view, size: view.frame.size, appearance: appearance))
                try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("switcher-hover-\(state)-\(suffix).png"))
            }
        }
    }
}
