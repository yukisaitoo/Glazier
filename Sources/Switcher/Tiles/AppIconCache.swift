import AppKit

/// The app icons the tiles show, one per running app, drawn to pixels off the main thread and kept.
@MainActor
final class AppIconCache {
    /// Called on the main thread each time an icon has been drawn, so that whoever shows icons can show it, and,
    /// with false, when an app turned out to have none.
    var onLoad: (_ processID: pid_t, _ hasIcon: Bool) -> Void = { _, _ in }

    private var icons: [pid_t: CGImage] = [:]
    private var loading: Set<pid_t> = []
    private let draw: @Sendable (pid_t, _ side: Int) -> CGImage?

    /// `draw` runs off the main thread. Tests stand their own in.
    init(draw: @escaping @Sendable (pid_t, _ side: Int) -> CGImage? = AppIconCache.drawIcon) {
        self.draw = draw
    }

    /// The icon of the app with this process ID, if it has been drawn yet. If not, or if the one held is smaller
    /// than `side` pixels, it is drawn now and `onLoad` is called when it is there.
    func icon(of processID: pid_t, side: Int) -> CGImage? {
        _ = load(processID, side: side)
        return icons[processID]
    }

    /// Whether the icon is held, at least `side` pixels wide. If not, it is being drawn and `onLoad` follows.
    func load(_ processID: pid_t, side: Int) -> Bool {
        guard (icons[processID]?.width ?? 0) < side else { return true }
        guard loading.insert(processID).inserted else { return false }
        DispatchQueue.global(qos: .userInitiated).async { [draw] in
            let drawn = draw(processID, side)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.loaded(drawn, for: processID) } }
        }
        return false
    }

    /// Lets go of the icons of apps that no longer have a window listed.
    func keep(only processIDs: Set<pid_t>) {
        icons = icons.filter { processIDs.contains($0.key) }
    }

    private func loaded(_ image: CGImage?, for processID: pid_t) {
        loading.remove(processID)
        if let image { icons[processID] = image }
        onLoad(processID, image != nil)
    }

    /// macOS draws an app icon with a margin around its rounded square, 100 points of a 1024 point icon on each side,
    /// and a soft shadow in that margin. This draws the icon at `side` pixels with 84 of them cut off: it fills its
    /// place in a tile but for a thin edge that keeps some of the shadow.
    /// See docs/research/ui-and-build.md "An app icon has a margin of 100 points in 1024".
    /// Safe off the main thread.
    nonisolated static func drawIcon(of processID: pid_t, side: Int) -> CGImage? {
        guard let icon = NSRunningApplication(processIdentifier: processID)?.icon, side > 0 else { return nil }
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
