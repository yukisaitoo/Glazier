import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing
import TestSupport

/// The switcher with the pointer on a tile, and on one of its buttons: states no `PreviewScenario` can be put into.
@MainActor
@Suite struct SwitcherHoverRenderGallery {
    @Test(.enabled(if: RenderFolder.isGiven), arguments: [("tile", nil), ("button", .close)] as [(String, DesktopWindow.Command?)])
    func writeHoverRenders(state: String, button: DesktopWindow.Command?) throws {
        try RenderFolder.write("switcher-hover-\(state)") { appearance in
            let view = try #require(SwitcherSample.view(
                windows: 7, selected: 1, size: .medium, displaySize: CGSize(width: 1680, height: 1050),
                isDark: appearance == .darkAqua, pictures: .captured) as? TileGridView)
            view.hover(3, button: button)
            return OffscreenRenderer.render(view, size: view.frame.size, appearance: appearance)
        }
    }
}
