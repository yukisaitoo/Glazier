import CoreGraphics
@testable import DesktopModel
import Testing
import WindowTracking

/// Answers each call with the next of the answers it was given, and counts the calls that reached it.
private final class ScriptedWindow: WindowCalls, @unchecked Sendable {
    enum Reply {
        case done
        case busy
        case refused
    }

    private var replies: [Reply]
    private(set) var callCount = 0

    init(_ replies: [Reply]) {
        self.replies = replies
    }

    private func next<Value>(_ value: Value) -> TrackingEngine.Answer<Value> {
        callCount += 1
        switch replies.isEmpty ? .done : replies.removeFirst() {
        case .done: return .value(value)
        case .busy: return .busy
        case .refused: return .refused
        }
    }

    func frame() -> TrackingEngine.Answer<CGRect> { next(CGRect(x: 1, y: 2, width: 3, height: 4)) }
    func setPosition(_ position: CGPoint) -> TrackingEngine.Answer<Void> { next(()) }
    func setSize(_ size: CGSize) -> TrackingEngine.Answer<Void> { next(()) }
}

struct WindowAccessTests {
    @Test func aCallThatIsAnsweredGivesItsValue() {
        let access = WindowAccess(ScriptedWindow([]))
        #expect(access.frame() == CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(access.setPosition(.zero))
        #expect(access.setSize(.zero))
        #expect(!access.appIsBusy)
    }

    @Test func onceTheAppIsBusyNoLaterCallIsSent() {
        let window = ScriptedWindow([.done, .busy])
        let access = WindowAccess(window)
        #expect(access.setSize(.zero))
        #expect(!access.setPosition(.zero))
        #expect(access.appIsBusy)
        #expect(!access.setSize(.zero))
        #expect(access.frame() == nil)
        #expect(window.callCount == 2)
    }

    @Test func aRefusedCallDoesNotStopTheNext() {
        let window = ScriptedWindow([.refused])
        let access = WindowAccess(window)
        #expect(!access.setSize(.zero))
        #expect(!access.appIsBusy)
        #expect(access.frame() != nil)
        #expect(window.callCount == 2)
    }
}
