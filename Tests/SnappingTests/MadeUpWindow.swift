import CoreGraphics
import DesktopModel
@testable import Snapping

/// A window that exists only in a test. It takes the frame it is given unless a rule says otherwise, and it
/// keeps a list of the calls made on it, each of which would be a round trip to the window's app.
final class MadeUpWindow: SnapWindow {
    enum Call: Equatable {
        case reading
        case frame
        case isResizable
        case minimumSize
        case enhancedUserInterface
        case setEnhancedUserInterface(Bool)
        case position(CGPoint)
        case size(CGSize)
    }

    var current: CGRect
    var role: String? = "AXWindow"
    var subrole: String? = "AXStandardWindow"
    var canResize = true
    var canMove = true
    private var takenWrites = 0, failedWrites = 0
    /// What the window answers when asked for its smallest size. Most apps do not answer.
    var statedMinimum: CGSize?
    var flag: Bool? = false
    /// The size the window takes when asked for one, with where it is at the time.
    var sizeRule: (CGSize, CGPoint) -> CGSize = { size, _ in size }
    /// How many writes of the size only show after the next read of the frame.
    var lateSizeWrites = 0
    private var lateSize: CGSize?
    /// How many more calls the app answers before it stops. Nil for an app that always answers.
    var answersLeft: Int?
    var calls: [Call] = []

    init(_ frame: CGRect) {
        current = frame
    }

    var writes: [Call] {
        calls.filter {
            switch $0 {
            case .position, .size, .setEnhancedUserInterface: true
            default: false
            }
        }
    }

    var refusedEveryWrite: Bool { failedWrites > 0 && takenWrites == 0 }

    private func note(_ wasTaken: Bool) -> Bool {
        if wasTaken { takenWrites += 1 } else { failedWrites += 1 }
        return wasTaken
    }

    private func answers(_ call: Call) -> Bool {
        calls.append(call)
        guard let left = answersLeft else { return true }
        answersLeft = max(left - 1, 0)
        return left > 0
    }

    func reading() -> WindowReading? {
        answers(.reading) ? WindowReading(frame: current, role: role, subrole: subrole) : nil
    }

    func frame() -> CGRect? {
        guard answers(.frame) else { return nil }
        defer { if let size = lateSize { (current.size, lateSize) = (size, nil) } }
        return current
    }

    func isResizable() -> Bool { !answers(.isResizable) || canResize }

    func minimumSize() -> CGSize? { answers(.minimumSize) ? statedMinimum : nil }

    func enhancedUserInterface() -> Bool? { answers(.enhancedUserInterface) ? flag : nil }

    func setEnhancedUserInterface(_ isOn: Bool) -> Bool {
        guard answers(.setEnhancedUserInterface(isOn)) else { return false }
        flag = isOn
        return true
    }

    func setPosition(_ position: CGPoint) -> Bool {
        guard note(answers(.position(position)) && canMove) else { return false }
        current.origin = position
        return true
    }

    func setSize(_ size: CGSize) -> Bool {
        guard note(answers(.size(size)) && canResize) else { return false }
        guard lateSizeWrites == 0 else {
            (lateSize, lateSizeWrites) = (sizeRule(size, current.origin), lateSizeWrites - 1)
            return true
        }
        current.size = sizeRule(size, current.origin)
        return true
    }
}

func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: width, height: height)
}
