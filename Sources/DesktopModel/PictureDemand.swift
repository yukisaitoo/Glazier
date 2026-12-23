import CoreGraphics

/// What the features that show pictures of windows need of the captures, taken together. Each speaks for itself
/// alone, so one that closes or is switched off does not take the pictures from another.
public struct PictureDemand: Equatable, Sendable {
    public enum Feature: Hashable, Sendable {
        case switcher
        case dockPreviews
    }

    private var open: Set<Feature> = []
    private var sizes: [Feature: CGSize] = [:]

    public init() {}

    public mutating func setOpen(_ isOpen: Bool, for feature: Feature) {
        if isOpen { open.insert(feature) } else { open.remove(feature) }
    }

    /// The largest size, in pixels, the feature shows a picture at. Zero when it is off.
    public mutating func setMaxPixelSize(_ size: CGSize, for feature: Feature) {
        sizes[feature] = size
    }

    /// Whether any of them has a panel on screen.
    public var isUiOpen: Bool { !open.isEmpty }

    /// Large enough for every feature that is on, and zero when none is.
    public var maxPixelSize: CGSize {
        sizes.values.reduce(.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
    }
}
