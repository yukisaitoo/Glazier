import AppKit
@testable import Snapping
import Testing
import TestSupport

@MainActor
struct SnapPreviewViewTests {
    /// An offscreen render draws the material as a flat fill and leaves its mask out, so this shows only that the
    /// view draws at the size it is given, with its edge. See docs/research/offscreen-rendering.md.
    @Test func drawsAtTheSizeItIsGivenWithItsEdge() throws {
        let view = SnapPreviewView()
        let bitmap = try #require(OffscreenRenderer.render(view, size: CGSize(width: 300, height: 200)))
        #expect(bitmap.size == CGSize(width: 300, height: 200))
        let edge = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: 1))
        let middle = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))
        #expect(edge != middle)
        if let folder = ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] {
            try OffscreenRenderer.writePng(bitmap, to: URL(fileURLWithPath: folder).appendingPathComponent("snap-preview.png"))
        }
    }

    @Test func theEdgeIsDarkerThanTheMiddleInLightModeAndLighterInDarkMode() throws {
        for (appearance, isDark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] {
            let bitmap = try #require(OffscreenRenderer.render(
                SnapPreviewView(), size: CGSize(width: 300, height: 200), appearance: appearance))
            let edge = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: 1)?.usingColorSpace(.sRGB)?.brightnessComponent)
            let middle = try #require(
                bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)?.brightnessComponent)
            #expect(isDark ? edge > middle : edge < middle)
        }
    }
}
