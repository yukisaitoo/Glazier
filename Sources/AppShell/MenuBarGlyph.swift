import AppKit

/// The app icon's shape for the menu bar: a frame, and a pane of glass tilted into it.
@MainActor
enum MenuBarGlyph {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let frame = NSBezierPath(roundedRect: NSRect(x: 2.75, y: 2.75, width: 12.5, height: 12.5), xRadius: 3.5, yRadius: 3.5)
            frame.lineWidth = 1.25
            frame.stroke()
            let pane = NSBezierPath(roundedRect: NSRect(x: -3.75, y: -3.75, width: 7.5, height: 7.5), xRadius: 1.75, yRadius: 1.75)
            var tilt = AffineTransform(translationByX: 10.75, byY: 10.75)
            tilt.rotate(byDegrees: 14)
            pane.transform(using: tilt)
            // A template image has one colour, so a cleared gap is what keeps the pane apart from the frame behind it.
            NSGraphicsContext.current?.compositingOperation = .clear
            pane.lineWidth = 2
            pane.stroke()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            pane.fill()
            return true
        }
        // A template image is tinted by the menu bar, so it follows light, dark and tinted menu bars.
        image.isTemplate = true
        image.accessibilityDescription = "Glazier"
        return image
    }()
}
