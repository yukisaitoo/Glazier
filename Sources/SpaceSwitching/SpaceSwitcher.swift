import AppKit
import DesktopModel
import Input
import os
import PrivateAPI
import SpaceSwitchCore

/// Switches Spaces. It owns the gesture tap and is the only caller of the C core.
///
/// The core keeps its state in unlocked file-level variables, so every call into it is made on the tap thread:
/// a request from the main actor goes there through `EventTapService.perform`, and what the core reports
/// comes back to the main actor.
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
    public var onDidSwitch: (Int, _ isMissionControlOpen: Bool) -> Void = { _, _ in }

    // The core's callbacks are plain C function pointers with no context, so they find the switcher here.
    fileprivate static weak var active: SpaceSwitcher?

    private let taps: EventTapService
    private var tap: EventTapService.Tap?
    private var observers: [NSObjectProtocol] = []

    /// Nil when macOS refuses the gesture tap, which is what happens without Accessibility.
    public init?(taps: EventTapService, settings: SpaceSettings) {
        self.taps = taps
        // Called here and not on the tap thread: the tap does not exist yet, so nothing else can be in the core.
        ssc_start(SyntheticEvent.tag, Bundle.main.bundleIdentifier ?? "Glazier")
        ssc_set_switch_will_post_callback(coreWillSwitch)
        ssc_set_switch_callback(coreDidSwitch)
        ssc_set_expose_query(coreAsksWhetherAppExposeIsUp)
        Self.apply(settings)
        let gestures = CGEventMask(1) << CGEventMask(kCGSEventGesture) | CGEventMask(1) << CGEventMask(kCGSEventDockControl)
        tap = taps.add(at: .cgSessionEventTap, events: gestures, canSwallow: true) { type, event in ssc_handle_event(type, event) }
        guard tap != nil else { return nil }
        Self.active = self
        observe()
    }

    public func switchSpace(_ direction: Direction) {
        let direction = direction == .left ? SSCDirectionLeft : SSCDirectionRight
        // A switch the core declines (at the last Space, or while the one before is still landing) stays silent.
        taps.perform { _ = ssc_switch(direction) }
    }

    public func update(_ settings: SpaceSettings) {
        taps.perform { Self.apply(settings) }
    }

    public func stop() {
        tap.map(taps.remove)
        tap = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.forEach(DistributedNotificationCenter.default().removeObserver)
        observers = []
    }

    private nonisolated static func apply(_ settings: SpaceSettings) {
        ssc_set_smooth_switching(settings.isSmooth)
        ssc_set_swipe_override(settings.overridesSwipe)
        ssc_set_overlay_detection_enabled(settings.detectsOverlays)
        checksMissionControl = settings.showsNumber
    }

    private func observe() {
        let taps = taps
        // The core only counts a switch as landed when this arrives.
        // See docs/research/spaces.md "A switch is only finished when the active-space notification arrives".
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { taps.perform { ssc_space_did_change() } }
        })
        // System Settings posts this when the natural scrolling switch is changed.
        // See docs/research/spaces.md "Swipe direction follows the natural scrolling setting".
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("SwipeScrollDirectionDidChangeNotification"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { taps.perform { ssc_natural_scrolling_changed() } }
        })
    }
}

// The core calls these on the tap thread. They are free functions, not closures written inside the main-actor
// class, so that Swift does not take them for main-actor code.

private func coreWillSwitch() {
    if checksMissionControl { switchStart = (ContinuousClock.now, MissionControlLook()) }
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            // Queued before the Dock has acted on the swipe, so the model hears of the switch before any of its windows move.
            Desktop.spaceSwitchPosted()
            SpaceSwitcher.active?.onWillSwitch()
        }
    }
}

/// One listing of the windows on screen, at the start of each trackpad swipe.
/// See docs/research/main-thread.md "Work done inside a tap callback delays the user's input".
private func coreAsksWhetherAppExposeIsUp() -> Bool {
    MissionControl.gesture() == .appExpose
}

private func coreDidSwitch(_ index: UInt32) {
    var isMissionControlOpen = false
    if checksMissionControl {
        // Looked at when the swipe is posted and again now: a switch made inside Mission Control may only land as
        // Mission Control closes.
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
    DispatchQueue.main.async { MainActor.assumeIsolated { SpaceSwitcher.active?.onDidSwitch(Int(index), isMissionControlOpen) } }
}

/// What the window manager had on screen at one moment: the gesture that reads as, and the levels and sizes of its
/// windows, for the log.
private struct MissionControlLook {
    let gesture: MissionControlOverlay.Gesture
    let description: String

    // Not the core's own check: that one reads the Dock's windows, which show nothing of Mission Control on macOS 27.
    // See docs/research/spaces.md "Mission Control and App Exposé are read from the window manager's overlay windows".
    init() {
        let surfaces = MissionControl.surfaces()
        gesture = MissionControl.gesture(in: surfaces)
        let ofTheWindowManager = surfaces.filter { $0.ownerName == MissionControlOverlay.windowManagerProcessName }
        let windows = ofTheWindowManager.map { "\($0.layer ?? 0) \(Int($0.bounds?.width ?? 0))x\(Int($0.bounds?.height ?? 0))" }
        description = "\(gesture), window manager windows [\(windows.joined(separator: ", "))]"
    }
}

/// When the swipe of the switch under way was posted, and what the window manager showed then. Tap thread only.
private nonisolated(unsafe) var switchStart: (time: ContinuousClock.Instant, look: MissionControlLook)?
private let switchLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "spaces")

/// Whether a landed switch is reported with Mission Control's state. The check lists every window on screen, so it
/// is skipped when nobody uses the answer. Read and written under the rule the core's own state follows: on the
/// tap thread, or before the tap exists.
private nonisolated(unsafe) var checksMissionControl = false
