import AppKit
import DesktopModel
import Input
import os
import PrivateAPI
import SpaceSwitchCore

/// Switches Spaces. It owns the gesture tap and makes every call that touches the C core's state.
///
/// The core keeps that state in unlocked file-level variables, so those calls are made on the tap thread: a
/// request from the main actor goes there through `EventTapService.perform`, and what the core reports comes back
/// to the main actor.
@MainActor
public final class SpaceSwitcher {
    public enum Direction: Sendable {
        case left
        case right
    }

    /// Runs when a switch is about to be posted.
    public var onWillSwitch: () -> Void = {}
    /// Runs when a switch this app made has landed, with the new Space's position from the left, starting at 0.
    /// `isMissionControlOpen` is only worked out while `SpaceSettings.showsNumber` is on, and is false otherwise.
    /// `display` is macOS's identifier of the display that switched: its UUID, or "Main" when all displays share one set
    /// of Spaces.
    public var onDidSwitch: (Int, _ isMissionControlOpen: Bool, _ display: String?) -> Void = { _, _, _ in }
    /// Runs when a switch has ended, and when one that was asked for was not made.
    public var onEnded: (SpaceSwitchReport) -> Void = { _ in }

    // The core's callbacks are plain C function pointers with no context, so they find the switcher here.
    fileprivate static weak var active: SpaceSwitcher?

    private let taps: EventTapService
    private var tap: EventTapService.Tap?
    private var observers: [NSObjectProtocol] = []
    private var waitingJump: WaitingJump?
    /// The step that was posted and has not landed: when it was, and the position of the Space it goes to.
    private var postedStep: (time: ContinuousClock.Instant, target: Int)?

    /// A jump under way, with the focus that follows it. Its start tells it from any other jump.
    private struct WaitingJump {
        /// What was left of the way when the last step was asked for.
        var jump: SpaceJumpResolver.Jump
        let start = ContinuousClock.now
        let focus: @MainActor () -> Void
    }

    /// Nil when macOS refuses the gesture tap, which is what happens without Accessibility.
    public init?(taps: EventTapService, settings: SpaceSettings) {
        self.taps = taps
        // Called here and not on the tap thread: the tap does not exist yet, so nothing else can be in the core.
        ssc_start(SyntheticEvent.tag, Bundle.main.bundleIdentifier ?? "Glazier")
        ssc_set_switch_will_post_callback(coreWillSwitch)
        ssc_set_switch_callback(coreDidSwitch)
        ssc_set_switch_declined_callback(coreDeclinedSwitch)
        ssc_set_expose_query(coreAsksWhetherAppExposeIsUp)
        Self.apply(settings)
        let gestures = CGEventMask(1) << CGEventMask(kCGSEventGesture) | CGEventMask(1) << CGEventMask(kCGSEventDockControl)
        tap = taps.add("swipes", at: .cgSessionEventTap, events: gestures, canSwallow: true) { type, event in
            ssc_handle_event(type, event)
        }
        guard tap != nil else { return nil }
        Self.active = self
        observe()
    }

    public func switchSpace(_ direction: Direction) {
        cancelJump()
        let direction = direction == .left ? SSCDirectionLeft : SSCDirectionRight
        // A switch the core declines (at the last Space, or while the one before is still landing) stays silent.
        taps.perform { _ = ssc_switch(direction) }
    }

    public func update(_ settings: SpaceSettings) {
        taps.perform { Self.apply(settings) }
    }

    /// Takes the display of a tracked window to the window's Space, one Space at a time with no animation, and then
    /// runs `focus`. Runs `focus` at once when `SpaceJumpResolver` finds nothing to jump to, and when a step fails:
    /// focusing the window then makes macOS slide to it. `focus` never runs for a jump that a newer one, or
    /// a switch the user made with this app's shortcuts or its trackpad swipe, has overtaken.
    /// The focus comes last because it starts macOS's slide when the window's Space is not showing.
    /// See docs/research/spaces.md "The Dock drops a faked swipe while it slides".
    public func jump(to windowID: CGWindowID, then focus: @escaping @MainActor () -> Void) {
        // A pick that needs no jump is focused at once, so an older jump still waiting must not focus after it.
        cancelJump()
        guard let window = Desktop.window(windowID) else { return focus() }
        let jump = SpaceJumpResolver.jump(
            to: window, rows: Desktop.spaceRows(), pointerDisplay: Self.pointerDisplay(), isGestureUp: MissionControl.gesture() != .none)
        guard let jump else {
            focus()
            let isElsewhere = !window.spaceIDs.isEmpty && Set(window.spaceIDs).isDisjoint(with: Desktop.spaces.visible)
            if isElsewhere { onEnded(SpaceSwitchReport(way: .jump, ending: .leftToMacOS)) }
            return
        }
        onWillSwitch()
        Self.bringForwardOnArrival(window.processID, at: jump.space)
        let waiting = WaitingJump(jump: jump, focus: focus)
        waitingJump = waiting
        postStep(of: waiting)
    }

    /// Otherwise the app last used on that Space comes forward for a moment, and counts as used just before the picked
    /// one. See docs/research/spaces.md "A Space brings its own front app forward on arrival".
    private static func bringForwardOnArrival(_ processID: pid_t, at space: UInt64) {
        var serialNumber = ProcessSerialNumber()
        guard ProcessSerialNumberForPID(processID, &serialNumber) == noErr else { return }
        SLSSpaceSetFrontPSN(CGSMainConnectionID(), space, serialNumber)
    }

    private func postStep(of waiting: WaitingJump) {
        let direction = waiting.jump.distance < 0 ? SSCDirectionLeft : SSCDirectionRight, start = waiting.start
        taps.perform {
            // The core calls back before `ssc_switch` returns, and the callbacks read this.
            jumpBeingStepped = start
            _ = ssc_switch(direction)
            jumpBeingStepped = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.longestJumpStep) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.waitingJump?.start == start, self.waitingJump?.jump == waiting.jump else { return }
                let isThere = Desktop.spaceRows().contains { $0.current == waiting.jump.space }
                self.finishJump(isThere ? .landed : .notAnnounced)
            }
        }
    }

    /// A Space changed. Comes after the core has been told, so the core takes the next step.
    private func continueJump() {
        guard var waiting = waitingJump else { return }
        switch SpaceJumpResolver.next(after: waiting.jump, rows: Desktop.spaceRows(), pointerDisplay: Self.pointerDisplay()) {
        case .wait: return
        case .arrived: finishJump(.landed)
        case .giveUp: finishJump(.landedElsewhere)
        case .step(let rest):
            waiting.jump = rest
            waitingJump = waiting
            postStep(of: waiting)
        }
    }

    private static func pointerDisplay() -> String? { ssc_copy_pointer_display() as String? }

    /// Drops a jump that is still waiting, so that its window is not focused. When the user goes somewhere themselves,
    /// a window picked a moment ago is not to pull them back.
    private func cancelJump() {
        guard waitingJump != nil else { return }
        waitingJump = nil
        onEnded(SpaceSwitchReport(way: .jump, ending: .overtaken))
    }

    /// The core posted a switch at `time`. This is heard later, on the main thread, and a window picked in between is
    /// the user's newer wish.
    fileprivate func switchWasPosted(at time: ContinuousClock.Instant, to target: Int) {
        if let waitingJump, waitingJump.start < time { cancelJump() }
        onWillSwitch()
        postedStep = (time, target)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.longestLanding) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.postedStep?.time == time else { return }
                self.postedStep = nil
                self.onEnded(SpaceSwitchReport(way: .step, ending: .notAnnounced))
            }
        }
    }

    fileprivate func switchLanded(
        on index: Int, of display: String?, at time: ContinuousClock.Instant, isMissionControlOpen: Bool
    ) {
        guard let posted = postedStep else { return }
        postedStep = nil
        onDidSwitch(index, isMissionControlOpen, display)
        onEnded(SpaceSwitchReport(
            way: .step, ending: index == posted.target ? .landed : .landedElsewhere, space: index,
            seconds: (time - posted.time) / .seconds(1)))
    }

    /// `jump` is the start of the jump the switch was a step of, or nil when the user asked for it.
    fileprivate func switchWasDeclined(_ reason: SSCDeclineReason, jump: ContinuousClock.Instant?) {
        let ending: SpaceSwitchReport.Ending = switch reason {
        case SSCDeclineReasonBusy: .busy
        case SSCDeclineReasonAtEdge: .atEdge
        default: .failed
        }
        if let jump {
            if waitingJump?.start == jump { finishJump(ending) }
            return
        }
        // Posting can fail after the switch was announced as about to be posted.
        if ending == .failed { postedStep = nil }
        onEnded(SpaceSwitchReport(way: .step, ending: ending))
    }

    /// The Space core gives up on a switch after a second (`kPendingSwitchTimeout` in `SpaceSwitchCore.c`).
    private static let longestLanding = 1.0
    /// Three times what the slowest step on record took. After it the user is better off with macOS's slide.
    private static let longestJumpStep = 0.25

    /// Ends the jump and focuses its window. macOS slides the rest of the way when the window's Space is not showing.
    private func finishJump(_ ending: SpaceSwitchReport.Ending) {
        guard let waiting = waitingJump else { return }
        waitingJump = nil
        let jump = waiting.jump
        let took = ContinuousClock.now - waiting.start
        let waited = took.formatted(.units(allowed: [.milliseconds], width: .narrow))
        switchLog.info("""
            jump to Space \(jump.index + 1) (id \(jump.space)): \(ending.rawValue, privacy: .public) \(waited, privacy: .public) \
            after the pick, last step from \(abs(jump.distance)) away
            """)
        // The focus compares the window's Space with the current one, to tell whether it is leaving a Space. The
        // tracking hears of the change by its own route, which may not have come round yet.
        Desktop.rereadSpaces()
        let isThere = ending == .landed
        if isThere { onDidSwitch(jump.index, false, jump.displayIdentifier) }
        waiting.focus()
        onEnded(SpaceSwitchReport(way: .jump, ending: ending, space: isThere ? jump.index : nil, seconds: took / .seconds(1)))
    }

    public func stop() {
        cancelJump()
        tap.map(taps.remove)
        tap = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        DistributedNotificationCenter.default().removeObserver(self)
        observers = []
    }

    private nonisolated static func apply(_ settings: SpaceSettings) {
        ssc_set_swipe_override(settings.overridesSwipe)
        checksMissionControl = settings.showsNumber
    }

    private func observe() {
        let taps = taps
        // The core only counts a switch as landed when this arrives.
        // See docs/research/spaces.md "A switch is only finished when the active-space notification arrives".
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                taps.perform { ssc_space_did_change() }
                self?.continueJump()
            }
        })
        // System Settings posts this when the natural scrolling switch is changed.
        // See docs/research/spaces.md "Swipe direction follows the natural scrolling setting".
        // At once: without that macOS holds it back until this app is the active one.
        // See docs/research/input.md "A distributed notification is held back from an inactive app".
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(naturalScrollingChanged), name: Notification.Name("SwipeScrollDirectionDidChangeNotification"),
            object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc private func naturalScrollingChanged() {
        taps.perform { ssc_natural_scrolling_changed() }
    }
}

// The core calls these on the tap thread. They are free functions, not closures written inside the main-actor
// class, so that Swift does not take them for main-actor code.

private func coreWillSwitch(_ target: UInt32) {
    let posted = ContinuousClock.now, isOfJump = jumpBeingStepped != nil
    if checksMissionControl { switchStart = (posted, MissionControlLook()) }
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            // Queued before the Dock has acted on the swipe, so the model hears of the switch before any of its windows move.
            Desktop.spaceSwitchPosted()
            // The user made any other switch, and it overtakes a jump.
            if !isOfJump { SpaceSwitcher.active?.switchWasPosted(at: posted, to: Int(target)) }
        }
    }
}

/// One listing of the windows on screen, at the start of each trackpad swipe.
/// See docs/research/input.md "Listing the windows on screen is fast enough for a tap".
private func coreAsksWhetherAppExposeIsUp() -> Bool {
    MissionControl.gesture() == .appExpose
}

private func coreDeclinedSwitch(_ reason: SSCDeclineReason) {
    let jump = jumpBeingStepped
    DispatchQueue.main.async { MainActor.assumeIsolated { SpaceSwitcher.active?.switchWasDeclined(reason, jump: jump) } }
}

private func coreDidSwitch(_ index: UInt32, _ display: CFString?) {
    let landed = ContinuousClock.now, display = display as String?
    var isMissionControlOpen = false
    if checksMissionControl {
        // Looked at when the swipe is posted and again now: Mission Control can read as closed at the moment a switch
        // made inside it lands. See docs/research/spaces.md "The shield is off screen when a switch made inside Mission
        // Control lands".
        let landing = MissionControlLook()
        isMissionControlOpen = landing.gesture == .missionControl || switchStart?.look.gesture == .missionControl
        let waited = switchStart.map { (ContinuousClock.now - $0.time).formatted(.units(allowed: [.milliseconds], width: .narrow)) }
        let start = switchStart?.look.description ?? "not looked at"
        switchLog.info("""
            landed on Space \(index + 1), \(waited ?? "?", privacy: .public) after the swipe. \
            At the swipe: \(start, privacy: .public). Now: \(landing.description, privacy: .public)
            """)
    }
    switchStart = nil
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            SpaceSwitcher.active?.switchLanded(
                on: Int(index), of: display, at: landed, isMissionControlOpen: isMissionControlOpen)
        }
    }
}

/// What the window manager had on screen at one moment: the gesture that reads as, and the levels and sizes of its
/// windows, for the log.
private struct MissionControlLook {
    let gesture: MissionControl.Gesture
    let description: String

    init() {
        let onScreen = OnScreenWindow.all()
        gesture = MissionControl.gesture(in: onScreen)
        let ofTheWindowManager = onScreen.filter { $0.ownerName == MissionControl.windowManagerProcessName }
        let windows = ofTheWindowManager.map { "\($0.layer ?? 0) \(Int($0.bounds?.width ?? 0))x\(Int($0.bounds?.height ?? 0))" }
        description = "\(gesture), window manager windows [\(windows.joined(separator: ", "))]"
    }
}

/// The start of the jump whose step the core is being asked for, or nil. Tap thread only.
private nonisolated(unsafe) var jumpBeingStepped: ContinuousClock.Instant?

/// When the swipe of the switch under way was posted, and what the window manager showed then. Tap thread only.
private nonisolated(unsafe) var switchStart: (time: ContinuousClock.Instant, look: MissionControlLook)?
private let switchLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "spaces")

/// Whether a landed switch is reported with Mission Control's state. The check lists every window on screen, so it
/// is skipped when nobody uses the answer. Read and written under the rule the core's own state follows: on the
/// tap thread, or before the tap exists.
private nonisolated(unsafe) var checksMissionControl = false
