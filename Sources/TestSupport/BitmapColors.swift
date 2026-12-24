import AppKit

extension NSBitmapImageRep {
    public func srgbColor(atFractionX fractionX: CGFloat, y fractionY: CGFloat) -> NSColor? {
        colorAt(x: Int(CGFloat(pixelsWide) * fractionX), y: Int(CGFloat(pixelsHigh) * fractionY))?.usingColorSpace(.sRGB)
    }

    /// The colours at the centres of a grid laid over the bitmap.
    private func sampledColors(perAxis count: Int) -> [NSColor] {
        let fractions = (0..<count).map { (CGFloat($0) + 0.5) / CGFloat(count) }
        return fractions.flatMap { x in fractions.compactMap { y in srgbColor(atFractionX: x, y: y) } }
    }

    public func highestSaturation(samplesPerAxis: Int) -> CGFloat {
        sampledColors(perAxis: samplesPerAxis).map(\.saturationComponent).max() ?? 0
    }

    /// A blank or single-colour render means the controls did not draw.
    public func distinctColorCount(samplesPerAxis: Int) -> Int {
        Set(sampledColors(perAxis: samplesPerAxis).map { color in
            [color.redComponent, color.greenComponent, color.blueComponent].map { Int($0 * 255) }
        }).count
    }
}

public enum AccentColor {
    /// Whether controls are drawn in a colour that a test can tell from grey: not so with Graphite.
    public static var isStrong: Bool {
        (NSColor.controlAccentColor.usingColorSpace(.sRGB)?.saturationComponent ?? 0) > 0.5
    }
}
