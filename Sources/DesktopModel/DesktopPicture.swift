import CoreGraphics
import WindowTracking

/// A window as it last looked, for a layer to show. Not `Sendable`: it is read and shown on the main thread.
public struct DesktopPicture {
    /// What a `CALayer` takes as its contents: an image, or a surface.
    public let layerContents: Any
    /// The size, in points, of the screen area the picture shows. A sheet that hangs past its window makes that
    /// area larger than the window.
    public let size: CGSize
    /// A surface belongs to a pixel buffer, which lives as long as this does. So a layer that shows
    /// `layerContents` keeps the picture it took them from.
    private let owner: Any?

    /// A picture that is a plain image, for previews and tests.
    public init(image: CGImage, size: CGSize) {
        (layerContents, self.size, owner) = (image, size, nil)
    }

    init?(_ picture: TrackingEngine.Picture) {
        guard let contents = picture.layerContents else { return nil }
        (layerContents, size, owner) = (contents, picture.size, picture)
    }
}
