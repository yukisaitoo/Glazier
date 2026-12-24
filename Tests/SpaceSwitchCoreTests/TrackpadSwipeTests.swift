import CoreGraphics
import PrivateAPI
import SpaceSwitchCore
import Testing

/// What the gesture tap swallows and what it lets through. `ssc_handle_event` switches the Space for real as soon as a
/// swipe has progress while it moves, or sideways velocity when it ends, so no event here may have either.
/// The core has one state for the whole process: the tests run one at a time.
@Suite(.serialized) final class TrackpadSwipeTests {
    private static let ownTag: Int64 = 0x7E57

    init() {
        ssc_start(Self.ownTag, "com.yukisaitoo.Glazier.tests")
        ssc_set_expose_query(nil)
        ssc_set_overlay_detection_enabled(true)
        ssc_set_swipe_override(false)
        ssc_set_swipe_override(true)
    }

    deinit {
        ssc_set_swipe_override(false)
        ssc_set_expose_query(nil)
    }

    /// An event as the trackpad makes it: from no process, and with no motion.
    private func event(_ type: Int, _ change: (CGEvent) -> Void = { _ in }) throws -> CGEvent {
        let event = try #require(CGEvent(source: nil))
        event.set(kCGSEventTypeField, Int64(type))
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        change(event)
        return event
    }

    private func swipe(
        _ phase: CGSGesturePhase, motion: Int = kCGGestureMotionHorizontal, _ change: (CGEvent) -> Void = { _ in }
    ) throws -> CGEvent {
        try event(kCGSEventDockControl) {
            $0.set(kCGEventGestureHIDType, Int64(kIOHIDEventTypeDockSwipe))
            $0.set(kCGEventGestureSwipeMotion, Int64(motion))
            $0.set(kCGEventGesturePhase, Int64(phase.rawValue))
            change($0)
        }
    }

    private func passes(_ event: CGEvent) -> Bool {
        ssc_handle_event(event.type, event) != nil
    }

    @Test func aSwipeIsSwallowedAndSoAreTheGestureEventsThatComeWithIt() throws {
        #expect(try passes(event(kCGSEventGesture)))
        #expect(try !passes(swipe(.began)))
        #expect(try !passes(event(kCGSEventGesture)))
        #expect(try !passes(swipe(.changed)))
    }

    @Test func theEndReachesTheDockWithoutItsMotionAndFreesWhatFollows() throws {
        _ = try passes(swipe(.began))
        let end = try swipe(.ended) {
            $0.set(kCGEventGestureSwipeProgress, 0.5)
            $0.set(kCGEventGestureSwipeVelocityY, 0.7)
        }
        #expect(passes(end))
        #expect(end.double(kCGEventGestureSwipeProgress) == 0)
        #expect(end.double(kCGEventGestureSwipeVelocityY) == 0)
        #expect(try passes(event(kCGSEventGesture)))
    }

    @Test func aCancelledSwipeIsSwallowedAndFreesWhatFollows() throws {
        _ = try passes(swipe(.began))
        #expect(try !passes(swipe(.cancelled)))
        #expect(try passes(event(kCGSEventGesture)))
    }

    @Test(arguments: [CGSGesturePhase.changed, .ended, .cancelled])
    func theRestOfASwipeThatWasNotTakenPassesUntouched(phase: CGSGesturePhase) throws {
        let rest = try swipe(phase) { $0.set(kCGEventGestureSwipeVelocityY, 0.7) }
        #expect(passes(rest))
        #expect(rest.double(kCGEventGestureSwipeVelocityY) > 0.6)
    }

    @Test func aSwipeBegunInAppExposeIsLeftToMacOS() throws {
        ssc_set_expose_query { true }
        #expect(try passes(swipe(.began)))
        #expect(try passes(swipe(.changed)))
        ssc_set_overlay_detection_enabled(false)
        #expect(try !passes(swipe(.began)))
    }

    /// The end of the first swipe never came. The second one, begun in App Exposé, must not be taken for the rest of it.
    @Test func aSwipeInAppExposeAlsoFreesOneThatNeverEnded() throws {
        _ = try passes(swipe(.began))
        ssc_set_expose_query { true }
        #expect(try passes(swipe(.began)))
        #expect(try passes(swipe(.changed)))
    }

    @Test func aVerticalSwipePasses() throws {
        #expect(try passes(swipe(.began, motion: 2)))
        #expect(try passes(event(kCGSEventGesture)))
    }

    @Test func eventsOfOurOwnAndOfOtherProgramsPass() throws {
        #expect(try passes(swipe(.began) { $0.setIntegerValueField(.eventSourceUserData, value: Self.ownTag) }))
        #expect(try passes(swipe(.began) { $0.setIntegerValueField(.eventSourceUnixProcessID, value: 4711) }))
        #expect(try passes(event(kCGSEventGesture)))
    }

    @Test func leavingSwipesToMacOSAlsoFreesOneUnderWay() throws {
        _ = try passes(swipe(.began))
        ssc_set_swipe_override(false)
        #expect(try passes(swipe(.began)))
        ssc_set_swipe_override(true)
        #expect(try passes(event(kCGSEventGesture)))
    }

    @Test func aSwipeUnderWayIsStillHeldAfterTheTapWasSwitchedOff() throws {
        _ = try passes(swipe(.began))
        let notice = try #require(CGEvent(source: nil))
        #expect(ssc_handle_event(.tapDisabledByTimeout, notice) != nil)
        #expect(try !passes(swipe(.changed)))
    }
}

extension CGEvent {
    fileprivate func set(_ field: Int, _ value: Int64) {
        CGEventField(rawValue: UInt32(field)).map { setIntegerValueField($0, value: value) }
    }

    fileprivate func set(_ field: Int, _ value: Double) {
        CGEventField(rawValue: UInt32(field)).map { setDoubleValueField($0, value: value) }
    }

    fileprivate func double(_ field: Int) -> Double {
        CGEventField(rawValue: UInt32(field)).map(getDoubleValueField) ?? .nan
    }
}
