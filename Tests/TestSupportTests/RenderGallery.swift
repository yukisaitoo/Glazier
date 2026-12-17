import AppKit
import Foundation
import SwiftUI
import Testing
import TestSupport

/// Writes every offscreen render as a PNG for visual review. Run it through `scripts/render.sh <dir>`.
/// Without GLAZIER_RENDER_DIR it does nothing, so a plain `swift test` leaves no files behind.
@MainActor
@Suite struct RenderGallery {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeRenders() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let size = CGSize(width: 480, height: 300)
            let bitmap = try #require(OffscreenRenderer.render(SampleSettingsPane(), size: size, appearance: appearance))
            try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("sample-settings-pane-\(suffix).png"))
        }
    }
}
