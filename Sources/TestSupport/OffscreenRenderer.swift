import AppKit
import SwiftUI

/// Draws a view to a bitmap without putting anything on screen.
///
/// The view is hosted in a window that is never ordered in. Controls that only draw correctly
/// inside a window (most AppKit-backed SwiftUI controls) still get one, but the user never sees it.
/// What this can and cannot reproduce: docs/research/offscreen-rendering.md.
@MainActor
public enum OffscreenRenderer {
    /// `prepare` runs once the view is laid out and before it is drawn, for a state only the live view can be put
    /// into, such as a pressed button.
    public static func render(
        _ view: NSView, size: CGSize, appearance: NSAppearance.Name = .aqua, prepare: ((NSView) -> Void)? = nil
    ) -> NSBitmapImageRep? {
        let backdrop = WindowBackdrop(frame: NSRect(origin: .zero, size: size))
        view.frame = backdrop.bounds
        view.autoresizingMask = [.width, .height]
        backdrop.addSubview(view)
        let window = FrontWindow(contentRect: backdrop.frame, styleMask: .borderless, backing: .buffered, defer: false)
        // The default is true, which would free the window under ARC's feet when it goes out of scope.
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = backdrop
        backdrop.layoutSubtreeIfNeeded()
        // SwiftUI finishes its first layout and its control setup on the next run-loop turn.
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        if let prepare {
            prepare(view)
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        guard let bitmap = backdrop.bitmapImageRepForCachingDisplay(in: backdrop.bounds) else { return nil }
        backdrop.cacheDisplay(in: backdrop.bounds, to: bitmap)
        return bitmap
    }

    public static func render(
        _ view: some View, size: CGSize, appearance: NSAppearance.Name = .aqua, prepare: ((NSView) -> Void)? = nil
    ) -> NSBitmapImageRep? {
        render(NSHostingView(rootView: view), size: size, appearance: appearance, prepare: prepare)
    }

    /// Refuses a picture drawn at less than two pixels to a point, as on a display that is not Retina: the gallery's
    /// page shows every picture at half its pixels, and this one would come out at half its size.
    public static func writePng(_ bitmap: NSBitmapImageRep, to url: URL) throws {
        // A width that is no whole number of points is rounded.
        guard CGFloat(bitmap.pixelsWide) > bitmap.size.width * 2 - 2 else {
            throw RenderError.tooFewPixels(wide: bitmap.pixelsWide, for: bitmap.size.width)
        }
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }
}

public enum RenderError: Error {
    case tooFewPixels(wide: Int, for: CGFloat)
}

/// A window whose controls draw as they do in the window the user is working in: a switch that is on and a
/// default button take the accent colour.
private final class FrontWindow: NSWindow {
    // AppKit asks the window this before it draws a control, and a window that is never shown answers no.
    // The method is not in the SDK, so this replaces it by name.
    // See docs/research/offscreen-rendering.md "A window that says it has the key appearance draws active controls".
    @objc func hasKeyAppearance() -> Bool { true }
}

/// Stands in for the window background, which `cacheDisplay` does not draw for a borderless window.
private final class WindowBackdrop: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
    }
}
