import CoreGraphics
import Foundation

/// Correlates an AX destroy with the WindowServer order-out for that same surface. Delivery for one window
/// says nothing about whether the app will announce its next close, so the exemption is single-use and
/// scoped by wid rather than becoming a permanent per-process capability.
struct AxDestroyCorrelation {
    static let horizon: TimeInterval = 2
    private var deliveredAt = [CGWindowID: TimeInterval]()

    mutating func note(_ wid: CGWindowID, at: TimeInterval) {
        discardExpired(at)
        deliveredAt[wid] = at
    }

    mutating func shouldProbe(_ wid: CGWindowID, at: TimeInterval) -> Bool {
        discardExpired(at)
        return deliveredAt.removeValue(forKey: wid) == nil
    }

    private mutating func discardExpired(_ at: TimeInterval) {
        deliveredAt = deliveredAt.filter { at - $0.value <= Self.horizon }
    }
}
