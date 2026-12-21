import Actions
import Snapping

extension Action {
    /// The layout a snapping action puts a window in. Nil for every other action.
    var snapLayout: SnapLayout? {
        switch self {
        case .leftHalf: .leftHalf
        case .rightHalf: .rightHalf
        case .topHalf: .topHalf
        case .bottomHalf: .bottomHalf
        case .fillScreen: .fill
        default: nil
        }
    }
}
