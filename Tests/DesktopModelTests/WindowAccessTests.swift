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
    func frameAndRoles() -> TrackingEngine.Answer<TrackingEngine.FrameAndRoles> {
        next(TrackingEngine.FrameAndRoles(frame: .zero, role: "AXWindow", subrole: nil))
    }
    func isResizable() -> TrackingEngine.Answer<Bool> { next(false) }
    func minimumSize() -> TrackingEngine.Answer<CGSize> { next(CGSize(width: 10, height: 10)) }
    func enhancedUserInterface() -> TrackingEngine.Answer<Bool> { next(true) }
    func setEnhancedUserInterface(_ isOn: Bool) -> TrackingEngine.Answer<Void> { next(()) }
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

    @Test func aBusyAppIsNotAskedForAnythingElse() {
        let window = ScriptedWindow([.busy])
        let access = WindowAccess(window)
        #expect(access.reading() == nil)
        #expect(access.minimumSize() == nil)
        #expect(access.enhancedUserInterface() == nil)
        #expect(!access.setEnhancedUserInterface(false))
        #expect(access.isResizable())
        #expect(window.callCount == 1)
    }

    /// The flag is the whole app's, and nothing else would put it back.
    @Test func switchingTheFlagBackOnIsSentToABusyAppToo() {
        let window = ScriptedWindow([.busy, .done])
        let access = WindowAccess(window)
        #expect(!access.setSize(.zero))
        #expect(access.setEnhancedUserInterface(true))
        #expect(window.callCount == 2)
        #expect(!access.setPosition(.zero))
        #expect(window.callCount == 2)
    }

    @Test func aWindowIsTakenForResizableUntilTheAppSaysOtherwise() {
        #expect(!WindowAccess(ScriptedWindow([])).isResizable())
        let refusing = WindowAccess(ScriptedWindow([.refused]))
        #expect(refusing.isResizable() && !refusing.appIsBusy)
    }

    @Test func anAppBusyWhenAskedWhetherItsWindowResizesIsNotAskedAgain() {
        let window = ScriptedWindow([.busy])
        let access = WindowAccess(window)
        #expect(access.isResizable() && access.appIsBusy)
        #expect(!access.setSize(.zero))
        #expect(window.callCount == 1)
    }

    @Test func aReadingCarriesTheFrameAndTheRoles() {
        let access = WindowAccess(ScriptedWindow([]))
        #expect(access.reading() == WindowReading(frame: .zero, role: "AXWindow", subrole: nil))
    }

    /// The scheduler keeps a hung app's calls apart until one is answered, so a block has to say which it was.
    @Test func itTellsWhetherTheAppAnswered() {
        let untouched = WindowAccess(ScriptedWindow([]))
        #expect(untouched.contact == .notAsked)
        let refused = WindowAccess(ScriptedWindow([.refused]))
        _ = refused.frame()
        #expect(refused.contact == .answered)
        let busy = WindowAccess(ScriptedWindow([.done, .busy, .done]))
        _ = busy.frame()
        busy.setSize(.zero)
        busy.setEnhancedUserInterface(true)
        #expect(busy.contact == .timedOut)
    }

    @Test func onlyAWindowThatRefusedEveryWriteIsSaidToRefuse() {
        func refuses(_ replies: [ScriptedWindow.Reply]) -> Bool {
            let access = WindowAccess(ScriptedWindow(replies))
            _ = access.frame()
            access.setPosition(.zero)
            access.setSize(.zero)
            return access.refusedEveryWrite
        }
        #expect(refuses([.done, .refused, .refused]))
        #expect(!refuses([.done, .refused, .done]) && !refuses([.done, .done, .refused]))
        // Silence is not a refusal, and neither is a read that failed.
        #expect(!refuses([.done, .refused, .busy]) && !refuses([.refused, .done, .done]))
        #expect(!WindowAccess(ScriptedWindow([])).refusedEveryWrite)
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
