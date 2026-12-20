import AppKit
import DesktopModel
import Input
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
    DispatchQueue.main.async { MainActor.assumeIsolated { SpaceSwitcher.active?.onWillSwitch() } }
}

private func coreDidSwitch(_ index: UInt32) {
    // Not the core's own check: that one reads the Dock's windows, which show nothing of Mission Control on macOS 27.
    // See docs/research/spaces.md "Mission Control and App Exposé are read from the window manager's overlay windows".
    let isMissionControlOpen = checksMissionControl && MissionControl.gesture() == .missionControl
    DispatchQueue.main.async { MainActor.assumeIsolated { SpaceSwitcher.active?.onDidSwitch(Int(index), isMissionControlOpen) } }
}

/// Whether a landed switch is reported with Mission Control's state. The check lists every window on screen, so it
/// is skipped when nobody uses the answer. Read and written under the rule the core's own state follows: on the
/// tap thread, or before the tap exists.
private nonisolated(unsafe) var checksMissionControl = false
