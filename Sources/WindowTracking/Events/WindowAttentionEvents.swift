import Cocoa

/// **The one channel that names the window the user just clicked, before the app has reacted to anything**: a type-13
/// `CGSEvent` that carries the target window id. What it covers and what was measured:
/// docs/research/window-tracking-facts.md "A click on another app's window is announced before anyone reacts to it".
///
/// **It covers exactly one scenario: the cross-app click, subtype 9.** Anything else that needs naming has to come
/// from the app's own Accessibility answer.
///
/// **Listen-only, and masked to type 13 alone.** It is not in the HID stream and it absorbs nothing, so it cannot gate
/// or delay input. It reads three integer fields and forwards them; keyboard events carry `field 51 = 0` and were
/// verified to expose no key content through this accessor.
///
/// **This is a prediction, not a transcription.** A click on a hung app names a window that then never takes key, and
/// stamping it anyway is the deliberate product decision: the WindowServer has already raised that window and made its
/// process frontmost, which is what the user just asked for.
///
/// Results reach the model through `AttentionEngine.directedAttention`.
class WindowAttentionEvents {
    /// CGS field ids. Not in `CGEventTypes.h`, but `CGEventGetIntegerValueField` is public API and these are
    /// the ids its private cousin `SLEventGetEventRecord` reads the same values from — cross-checked field by
    /// field against the raw `SLSEventRecord` on macOS 26.6.
    /// The force unwraps can't fail: an imported C enum's `init(rawValue:)` accepts any value.
    private enum Fields {
        static let targetPid = CGEventField(rawValue: 40)!
        static let windowId = CGEventField(rawValue: 51)!
        static let recordLength = CGEventField(rawValue: 50)!
        static let subtype = CGEventField(rawValue: 83)!
    }
    /// The mask is this bit alone. `CGEventType` has no case for AppKit-defined events.
    private static let appKitDefinedType = Int(NSEvent.EventType.appKitDefined.rawValue)
    /// the record length every measured AppKit-defined event carried, used as the layout probe
    private static let expectedRecordLength = 248

    /// What to listen for, on the annotated session tap, without swallowing anything. The app's one owner of
    /// event taps creates the tap and hands each event to `handle`.
    static let eventsOfInterest = CGEventMask(1 << appKitDefinedType)

    /// Called on the tap's thread.
    static func handle(_ event: CGEvent) {
        guard event.type.rawValue == UInt32(appKitDefinedType) else { return }
        decode(event)
    }

    /// **Fails closed on an unknown layout.** If the record length is not what every measurement produced,
    /// the field ids may mean something else on this OS build and a wid read from them would be a guess. The
    /// event is dropped and nothing is stamped.
    private static func decode(_ event: CGEvent) {
        let length = event.getIntegerValueField(Fields.recordLength)
        guard length == expectedRecordLength else {
            return Logger.warning { "attention tap: dropped an event of record length \(length), expected \(expectedRecordLength)" }
        }
        let subtype = Int(event.getIntegerValueField(Fields.subtype))
        guard let kind = AttentionSubtype(rawValue: subtype) else {
            return Logger.debug { "attention tap: unhandled subtype \(subtype)" }
        }
        let wid = CGWindowID(truncatingIfNeeded: event.getIntegerValueField(Fields.windowId))
        let pid = pid_t(truncatingIfNeeded: event.getIntegerValueField(Fields.targetPid))
        guard wid != 0, pid > 0 else { return }
        DispatchQueue.main.async { deliver(kind, pid: pid, wid: wid) }
    }

    private static func deliver(_ kind: AttentionSubtype, pid: pid_t, wid: CGWindowID) {
        // Glazier's own panels take no attention: the switcher appearing is not the user going somewhere.
        guard pid != AXUIElement.currentProcessPid else { return }
        switch kind {
        case .clickActivate, .clickReactivate, .commandBacktick:
            AttentionEngine.directedAttention(pid: pid, wid: wid)
        case .resignA, .resignB:
            // Never a winner. A resign fires in pairs a millisecond apart, and one of them has been measured
            // naming the window that had just ACQUIRED key — so "the last resign names who really had it" is
            // false, and a hung app can leave a Space with no key window at all while its resign still fired.
            break
        }
    }
}

/// The type-13 subtypes with a known sender inside the WindowServer, each traced to its `CPXPostEvent` call
/// site; the rest are logged as unhandled. Of the acquire subtypes only 9 has been seen posting; 22 and 23 are
/// the observed resign pair, decoded only so `deliver` can ignore them (`WindowAttentionEvents`). 18 and 19 are
/// decoded anyway so that an OS build which starts posting them is acted on.
enum AttentionSubtype: Int {
    /// `CGXSendDeferredAct` — a click that activates another app's window.
    case clickActivate = 9
    /// `CGXSendReactivate` — would be a click re-activating the already-front app's window. Never observed:
    /// that click emits no type-13 at all.
    case clickReactivate = 18
    /// `_XCycleWindows` — would be the WindowServer's own Cmd+` cycle. Never observed: Cmd+` emits KeyDown,
    /// KeyUp and the resign pair, and nothing else.
    case commandBacktick = 19
    case resignA = 22
    case resignB = 23
}
