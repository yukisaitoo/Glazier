import AppKit
import Foundation
import SpaceSwitching
import Testing
import TestSupport

@MainActor
@Suite struct SpaceNumberViewTests {
    private func render(_ number: String, _ appearance: NSAppearance.Name = .aqua) throws -> NSBitmapImageRep {
        let view = SpaceNumberView()
        view.number = number
        return try #require(OffscreenRenderer.render(view, size: view.frame.size, appearance: appearance))
    }

    @Test func drawsTheNumber() throws {
        let blank = try #require(try render("").representation(using: .png, properties: [:]))
        let two = try #require(try render("2").representation(using: .png, properties: [:]))
        #expect(blank != two)
    }

    /// Writes the box as PNGs for visual review. Run it through `scripts/render.sh <dir>`. Without
    /// GLAZIER_RENDER_DIR it does nothing.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeRenderGallery() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            try OffscreenRenderer.writePng(try render("2", appearance), to: folder.appendingPathComponent("space-number-\(suffix).png"))
        }
    }
}
