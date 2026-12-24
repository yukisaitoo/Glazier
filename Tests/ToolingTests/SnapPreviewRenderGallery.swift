import CoreGraphics
@testable import Snapping
import Testing
import TestSupport

/// The snap preview. Its material draws as a flat fill, so only the size and the edge can be judged.
@MainActor
@Suite struct SnapPreviewRenderGallery {
    @Test(.enabled(if: RenderFolder.isGiven))
    func writeSnapPreviewRenders() throws {
        try RenderFolder.write("snap-preview") {
            OffscreenRenderer.render(SnapPreviewView(), size: CGSize(width: 300, height: 200), appearance: $0)
        }
    }
}
