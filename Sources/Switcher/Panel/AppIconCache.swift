import AppKit

/// The app icons the tiles show, one per running app, drawn to pixels off the main thread and kept.
@MainActor
final class AppIconCache {
    /// Called on the main thread each time an icon has been drawn, so that whoever shows icons can show it.
    var onLoad: () -> Void = {}

    private var icons: [pid_t: CGImage] = [:]
    private var loading: Set<pid_t> = []

    /// The icon of the app with this process ID, if it has been drawn yet. If not, or if the one held is smaller
    /// than `side` pixels, it is drawn now and `onLoad` is called when it is there.
    func icon(of processID: pid_t, side: Int) -> CGImage? {
        let held = icons[processID]
        if (held?.width ?? 0) < side, loading.insert(processID).inserted {
            DispatchQueue.global(qos: .userInitiated).async {
                let drawn = Self.draw(NSRunningApplication(processIdentifier: processID)?.icon, side: side)
                DispatchQueue.main.async { MainActor.assumeIsolated { self.loaded(drawn, for: processID) } }
            }
        }
        return held
    }

    /// Lets go of the icons of apps that no longer have a window listed.
    func keep(only processIDs: Set<pid_t>) {
        icons = icons.filter { processIDs.contains($0.key) }
    }

    private func loaded(_ image: CGImage?, for processID: pid_t) {
        loading.remove(processID)
        guard let image else { return }
        icons[processID] = image
        onLoad()
    }

    /// macOS draws an app icon with a margin around its rounded square: 84 points of a 1024 point icon, on each
    /// side. This draws the icon at `side` pixels with the margin cut off, so that it fills its place in a tile.
    /// Safe off the main thread.
    private nonisolated static func draw(_ icon: NSImage?, side: Int) -> CGImage? {
        guard let icon, side > 0 else { return nil }
        let margin = 84.0 * Double(side) / (1024 - 84 * 2)
        // Asked for with the margin, so that what is left after cutting it off is `side` wide.
        var proposed = CGRect(x: 0, y: 0, width: Double(side) + margin * 2, height: Double(side) + margin * 2)
        let hints: [NSImageRep.HintKey: Any] = [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        guard let whole = icon.cgImage(forProposedRect: &proposed, context: nil, hints: hints) else { return nil }
        let cut = margin * Double(whole.width) / proposed.width
        let inner = CGRect(x: cut, y: cut, width: Double(whole.width) - cut * 2, height: Double(whole.height) - cut * 2).integral
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let cropped = whole.cropping(to: inner), let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo) else { return nil }
        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }
}
