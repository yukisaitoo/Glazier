#if DEBUG
import CoreGraphics

/// A window's frame as the probes write it to their JSON.
struct WindowFrame: Encodable, Equatable {
    let x, y, width, height: Double

    init(_ rect: CGRect) {
        (x, y, width, height) = (rect.origin.x, rect.origin.y, rect.width, rect.height)
    }
}
#endif
