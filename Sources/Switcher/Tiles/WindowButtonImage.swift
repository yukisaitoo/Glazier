import AppKit
import DesktopModel

/// The three window buttons as a tile shows them, drawn like the buttons of a title bar: flat discs, grey on a
/// tile that is neither selected nor under the pointer, as on a window that is not in front, and with their
/// symbol while the pointer is on them.
@MainActor
enum WindowButtonImage {
    struct Look: Hashable {
        let command: DesktopWindow.Command
        /// In colour. Else grey.
        var isActive = false
        /// With its symbol.
        var isHovered = false
        /// The window is in full screen, which turns the full screen button's symbol around.
        var isFullscreen = false
        var isDark = false
        var scale: CGFloat = 2
    }

    private struct Key: Hashable {
        let look: Look
        /// The user's accent colour is Graphite, which makes the system's own window buttons grey.
        let isGraphite: Bool
    }

    private static var images: [Key: CGImage] = [:]

    static func image(_ look: Look) -> CGImage? {
        let key = Key(look: look, isGraphite: isGraphite)
        if let image = images[key] { return image }
        let side = NativeLook.windowButtonSize, pixels = Int((side * look.scale).rounded())
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Drawn with y growing downward, as the symbols' points are given.
        context.translateBy(x: 0, y: CGFloat(pixels))
        context.scaleBy(x: look.scale, y: -look.scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(key, NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let image = context.makeImage()
        images[key] = image
        return image
    }

    private static var isGraphite: Bool { NSColor.currentControlTint == .graphiteControlTint }

    private struct Palette {
        let fill: NSColor
        let stroke: NSColor
        let symbol: NSColor
    }

    private static func draw(_ key: Key, _ bounds: NSRect) {
        let look = key.look
        let palette = look.isActive || look.isHovered ? colors(look.command, isGraphite: key.isGraphite) : inactiveColors(look.isDark)
        let disk = NSBezierPath(ovalIn: bounds.insetBy(dx: 0.25, dy: 0.25))
        palette.fill.setFill()
        disk.fill()
        palette.stroke.setStroke()
        disk.lineWidth = 0.5
        disk.stroke()
        if look.isHovered { drawSymbol(look.command, bounds, palette.symbol, look.isFullscreen) }
    }

    /// The grey macOS gives the buttons of a window that is not in front.
    private static func inactiveColors(_ isDark: Bool) -> Palette {
        isDark ? Palette(fill: rgb(0.35, 0.35, 0.37), stroke: rgb(0.29, 0.29, 0.31), symbol: .clear)
            : Palette(fill: rgb(0.80, 0.80, 0.81), stroke: rgb(0.71, 0.71, 0.72), symbol: .clear)
    }

    private static func colors(_ command: DesktopWindow.Command, isGraphite: Bool) -> Palette {
        if isGraphite { return Palette(fill: rgb(0.56, 0.56, 0.58), stroke: rgb(0.48, 0.48, 0.50), symbol: rgb(0.20, 0.20, 0.22)) }
        switch command {
        case .close: return Palette(fill: rgb(1, 0.373, 0.341), stroke: rgb(0.878, 0.267, 0.243), symbol: rgb(0.30, 0, 0))
        case .toggleMinimized: return Palette(fill: rgb(0.996, 0.737, 0.180), stroke: rgb(0.871, 0.631, 0.137), symbol: rgb(0.60, 0.34, 0))
        case .toggleFullScreen: return Palette(fill: rgb(0.157, 0.784, 0.251), stroke: rgb(0.102, 0.671, 0.161), symbol: rgb(0, 0.40, 0))
        }
    }

    private static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    private static func drawSymbol(_ command: DesktopWindow.Command, _ bounds: NSRect, _ color: NSColor, _ isFullscreen: Bool) {
        let point = { (x: CGFloat, y: CGFloat) in NSPoint(x: bounds.width * x, y: bounds.height * y) }
        let symbol = NSBezierPath()
        symbol.lineWidth = 1.1
        color.setStroke()
        color.setFill()
        switch command {
        case .toggleMinimized:
            symbol.move(to: point(0.22, 0.5))
            symbol.line(to: point(0.78, 0.5))
            symbol.stroke()
        case .close:
            symbol.move(to: point(0.30, 0.30))
            symbol.line(to: point(0.70, 0.70))
            symbol.move(to: point(0.70, 0.30))
            symbol.line(to: point(0.30, 0.70))
            symbol.stroke()
        case .toggleFullScreen:
            // Two triangles: back to back to enter full screen, their points facing to leave it.
            let triangles = isFullscreen
                ? [[point(0.5, 0.5), point(0.12, 0.5), point(0.5, 0.12)], [point(0.5, 0.5), point(0.5, 0.88), point(0.88, 0.5)]]
                : [[point(0.25, 0.25), point(0.25, 0.65), point(0.65, 0.25)], [point(0.75, 0.75), point(0.35, 0.75), point(0.75, 0.35)]]
            for points in triangles {
                symbol.removeAllPoints()
                symbol.move(to: points[0])
                points.dropFirst().forEach(symbol.line)
                symbol.close()
                symbol.fill()
            }
        }
    }
}
