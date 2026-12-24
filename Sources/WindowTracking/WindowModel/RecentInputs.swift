import CoreGraphics
import Foundation

/// The last inputs the reducer got, to say what led up to a fault. Kept as they came and only put into words when a
/// fault is reported.
struct RecentInputs {
    static let capacity = 200

    private var inputs = [(at: TimeInterval, input: ReducerInput)]()
    /// Where the next input goes once `inputs` is full: the oldest is there.
    private var next = 0

    var count: Int { inputs.count }

    mutating func append(_ input: ReducerInput, at now: TimeInterval) {
        guard inputs.count == Self.capacity else { return inputs.append((now, input)) }
        inputs[next] = (now, input)
        next = (next + 1) % Self.capacity
    }

    func wasCreated(_ wid: CGWindowID, since time: TimeInterval) -> Bool {
        inputs.contains { entry in
            guard entry.at >= time, case .windowCreated(wid, _, _) = entry.input else { return false }
            return true
        }
    }

    /// Every input, oldest first, as its name and window numbers with how many seconds ago it came. It holds no title.
    func described(before now: TimeInterval) -> [String] {
        (inputs[next...] + inputs[..<next]).map {
            String(format: "%.1fs %@", $0.at - now, TrackedWindowStateBridge.describe($0.input))
        }
    }

    /// The last `limit` of the lines `described` gave that name this window.
    static func lines(_ described: [String], about wid: CGWindowID, limit: Int) -> [String] {
        described.filter { $0.split { !$0.isNumber && $0 != "#" }.contains("#\(wid)") }.suffix(limit)
    }
}
