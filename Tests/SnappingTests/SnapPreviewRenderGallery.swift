import AppKit
@testable import Snapping
import Testing
import TestSupport

/// Writes the snap preview as PNGs for visual review. Run it through `scripts/render.sh <dir>`. Without
/// GLAZIER_RENDER_DIR it does nothing. The material draws as a flat fill, so only the size and the edge can be judged.
@MainActor
@Suite struct SnapPreviewRenderGallery {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeSnapPreviewRenders() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let bitmap = try #require(OffscreenRenderer.render(
                SnapPreviewView(), size: CGSize(width: 300, height: 200), appearance: appearance))
            try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("snap-preview-\(suffix).png"))
        }
    }
}
