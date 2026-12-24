import AppKit
import SwiftUI
import Testing
import TestSupport

@MainActor
@Suite struct OffscreenRendererTests {
    private let size = CGSize(width: 120, height: 80)
    private let paneSize = CGSize(width: 480, height: 300)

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

    @Test func aPictureWithOnePixelToAPointIsNotWritten() throws {
        func bitmap(pixels: Int) throws -> NSBitmapImageRep {
            let made = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: 80, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            made.size = size
            return made
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "glazier-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "picture.png")
        #expect(throws: RenderError.self) { try OffscreenRenderer.writePng(bitmap(pixels: 120), to: file) }
        #expect(!FileManager.default.fileExists(atPath: file.path))
        try OffscreenRenderer.writePng(bitmap(pixels: 240), to: file)
        #expect(FileManager.default.fileExists(atPath: file.path))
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
        let bitmap = try #require(OffscreenRenderer.render(SampleSettingsPane(), size: paneSize))
        #expect(bitmap.distinctColorCount(samplesPerAxis: 40) > 8)
    }

    /// Fails if a switch that is on comes out grey, as it does in a window without the key appearance. It also
    /// fails on a Mac whose accent colour is Graphite, which is grey.
    @Test func drawsControlsAsInTheFrontWindow() throws {
        let toggle = Toggle("", isOn: .constant(true)).toggleStyle(.switch).labelsHidden()
        let bitmap = try #require(OffscreenRenderer.render(toggle, size: CGSize(width: 60, height: 40)))
        #expect(bitmap.highestSaturation(samplesPerAxis: 40) > 0.5)
    }

    /// With Increase Contrast on in System Settings the two would differ, so the test is skipped there.
    @Test(.enabled(if: !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast))
    func aHighContrastAppearanceDrawsAsThePlainOne() throws {
        let plain = try #require(OffscreenRenderer.render(SampleSettingsPane(), size: paneSize, appearance: .aqua))
        let named = try #require(
            OffscreenRenderer.render(SampleSettingsPane(), size: paneSize, appearance: .accessibilityHighContrastAqua))
        #expect(plain.representation(using: .png, properties: [:]) == named.representation(using: .png, properties: [:]))
    }

    @Test func theContrastEnvironmentValueChangesWhatSwiftUIDraws() throws {
        let increased = SampleSettingsPane().environment(\._colorSchemeContrast, .increased)
        let plain = try #require(OffscreenRenderer.render(SampleSettingsPane(), size: paneSize))
        let contrast = try #require(OffscreenRenderer.render(increased, size: paneSize))
        #expect(plain.representation(using: .png, properties: [:]) != contrast.representation(using: .png, properties: [:]))
    }

    @Test func textKeepsItsSizeAtALargerDynamicTypeSize() throws {
        let text = Text("Switch Spaces instantly").font(.body)
        let size = CGSize(width: 300, height: 60)
        let large = try #require(OffscreenRenderer.render(text.environment(\.dynamicTypeSize, .large), size: size))
        let largest = try #require(OffscreenRenderer.render(text.environment(\.dynamicTypeSize, .accessibility5), size: size))
        #expect(large.representation(using: .png, properties: [:]) == largest.representation(using: .png, properties: [:]))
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

    /// The colours at the centres of a grid laid over the bitmap.
    private func sampledColors(perAxis count: Int) -> [NSColor] {
        let fractions = (0..<count).map { (CGFloat($0) + 0.5) / CGFloat(count) }
        return fractions.flatMap { x in fractions.compactMap { y in srgbColor(atFractionX: x, y: y) } }
    }

    func highestSaturation(samplesPerAxis: Int) -> CGFloat {
        sampledColors(perAxis: samplesPerAxis).map(\.saturationComponent).max() ?? 0
    }

    /// A blank or single-colour render means the controls did not draw.
    func distinctColorCount(samplesPerAxis: Int) -> Int {
        Set(sampledColors(perAxis: samplesPerAxis).map { color in
            [color.redComponent, color.greenComponent, color.blueComponent].map { Int($0 * 255) }
        }).count
    }
}
