import AppKit
import SwiftUI

/// Draws a view to a bitmap without putting anything on screen.
///
/// The view is hosted in a window that is never ordered in. Controls that only draw correctly
/// inside a window (most AppKit-backed SwiftUI controls) still get one, but the user never sees it.
/// What this can and cannot reproduce: docs/research/offscreen-rendering.md.
@MainActor
public enum OffscreenRenderer {
    public static func render(_ view: NSView, size: CGSize, appearance: NSAppearance.Name = .aqua) -> NSBitmapImageRep? {
        let backdrop = WindowBackdrop(frame: NSRect(origin: .zero, size: size))
        view.frame = backdrop.bounds
        view.autoresizingMask = [.width, .height]
        backdrop.addSubview(view)
        let window = NSWindow(contentRect: backdrop.frame, styleMask: .borderless, backing: .buffered, defer: false)
        // The default is true, which would free the window under ARC's feet when it goes out of scope.
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = backdrop
        backdrop.layoutSubtreeIfNeeded()
        // SwiftUI finishes its first layout and its control setup on the next run-loop turn.
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        guard let bitmap = backdrop.bitmapImageRepForCachingDisplay(in: backdrop.bounds) else { return nil }
        backdrop.cacheDisplay(in: backdrop.bounds, to: bitmap)
        return bitmap
    }

    public static func render(_ view: some View, size: CGSize, appearance: NSAppearance.Name = .aqua) -> NSBitmapImageRep? {
        render(NSHostingView(rootView: view), size: size, appearance: appearance)
    }

    public static func writePng(_ bitmap: NSBitmapImageRep, to url: URL) throws {
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }
}

/// Stands in for the window background, which `cacheDisplay` does not draw for a borderless window.
private final class WindowBackdrop: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
    }
}
