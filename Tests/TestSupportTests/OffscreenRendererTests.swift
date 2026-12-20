import AppKit
import SwiftUI
import Testing
import TestSupport

@MainActor
@Suite struct OffscreenRendererTests {
    private let size = CGSize(width: 120, height: 80)

    @Test func drawsAnAppKitView() throws {
        let bitmap = try #require(OffscreenRenderer.render(FilledView(color: .systemRed), size: size))
        let centre = try #require(bitmap.srgbColor(atFractionX: 0.5, y: 0.5))
        #expect(centre.redComponent > 0.8)
        #expect(centre.blueComponent < 0.4)
    }

    @Test func drawsASwiftUIView() throws {
        let bitmap = try #require(OffscreenRenderer.render(Color.blue, size: size))
        let centre = try #require(bitmap.srgbColor(atFractionX: 0.5, y: 0.5))
        #expect(centre.blueComponent > 0.8)
        #expect(centre.redComponent < 0.4)
    }

    @Test func bitmapCoversTheRequestedSize() throws {
        let bitmap = try #require(OffscreenRenderer.render(Color.blue, size: size))
        #expect(bitmap.size == size)
    }

    @Test func followsTheRequestedAppearance() throws {
        let light = try #require(OffscreenRenderer.render(Color.clear, size: size, appearance: .aqua))
        let dark = try #require(OffscreenRenderer.render(Color.clear, size: size, appearance: .darkAqua))
        let lightBackground = try #require(light.srgbColor(atFractionX: 0.5, y: 0.5))
        let darkBackground = try #require(dark.srgbColor(atFractionX: 0.5, y: 0.5))
        #expect(lightBackground.brightnessComponent > 0.8)
        #expect(darkBackground.brightnessComponent < 0.3)
    }

    @Test func drawsWindowBackedSwiftUIControls() throws {
        let bitmap = try #require(OffscreenRenderer.render(SampleSettingsPane(), size: CGSize(width: 480, height: 300)))
        #expect(bitmap.distinctColorCount(samplesPerAxis: 40) > 8)
    }

    /// Fails if a switch that is on comes out grey, as it does in a window without the key appearance. It also
    /// fails on a Mac whose accent colour is Graphite, which is grey.
    @Test func drawsControlsAsInTheFrontWindow() throws {
        let toggle = Toggle("", isOn: .constant(true)).toggleStyle(.switch).labelsHidden()
        let bitmap = try #require(OffscreenRenderer.render(toggle, size: CGSize(width: 60, height: 40)))
        #expect(bitmap.highestSaturation(samplesPerAxis: 40) > 0.5)
    }
}

private final class FilledView: NSView {
    private let color: NSColor

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }
}

extension NSBitmapImageRep {
    func srgbColor(atFractionX fractionX: CGFloat, y fractionY: CGFloat) -> NSColor? {
        colorAt(x: Int(CGFloat(pixelsWide) * fractionX), y: Int(CGFloat(pixelsHigh) * fractionY))?.usingColorSpace(.sRGB)
    }

    func highestSaturation(samplesPerAxis: Int) -> CGFloat {
        var highest: CGFloat = 0
        for column in 0..<samplesPerAxis {
            for row in 0..<samplesPerAxis {
                let fractionX = (CGFloat(column) + 0.5) / CGFloat(samplesPerAxis)
                let fractionY = (CGFloat(row) + 0.5) / CGFloat(samplesPerAxis)
                highest = max(highest, srgbColor(atFractionX: fractionX, y: fractionY)?.saturationComponent ?? 0)
            }
        }
        return highest
    }

    /// A blank or single-colour render means the controls did not draw.
    func distinctColorCount(samplesPerAxis: Int) -> Int {
        var seen = Set<[Int]>()
        for column in 0..<samplesPerAxis {
            for row in 0..<samplesPerAxis {
                let fractionX = (CGFloat(column) + 0.5) / CGFloat(samplesPerAxis)
                let fractionY = (CGFloat(row) + 0.5) / CGFloat(samplesPerAxis)
                guard let color = srgbColor(atFractionX: fractionX, y: fractionY) else { continue }
                seen.insert([color.redComponent, color.greenComponent, color.blueComponent].map { Int($0 * 255) })
            }
        }
        return seen.count
    }
}
