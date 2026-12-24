import AppKit
import Foundation
import TestSupport

/// Where the galleries write their pictures, for `scripts/render.sh` and `scripts/gallery.sh`. A gallery is a tool that
/// runs as a test: without GLAZIER_RENDER_DIR there is no folder, and it is skipped.
enum RenderFolder {
    static let url = ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"].map { URL(fileURLWithPath: $0) }
    static var isGiven: Bool { url != nil }

    enum Problem: Error {
        case notGiven
        case notDrawn(String)
    }

    static func file(_ name: String) throws -> URL {
        guard let url else { throw Problem.notGiven }
        return url.appendingPathComponent(name)
    }

    /// Writes `<name>-light.png` and `<name>-dark.png`. `draw` is asked once for each, for a view of its own.
    @MainActor
    static func write(_ name: String, draw: (NSAppearance.Name) throws -> NSBitmapImageRep?) throws {
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            guard let bitmap = try draw(appearance) else { throw Problem.notDrawn(name) }
            try OffscreenRenderer.writePng(bitmap, to: file("\(name)-\(suffix).png"))
        }
    }
}
