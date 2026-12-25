import Foundation

/// The notifications every observer subscribes, deliberately narrow. `kAXFocusedUIElementChanged` is NOT here
/// and must never be: JetBrains-derived apps, LibreOffice and MATLAB have trouble when another app listens for it.
enum AxNotificationCapability: CaseIterable, Hashable {
    case focusedWindowChanged
    case mainWindowChanged
    /// **The title, pushed instead of polled.** There is no WindowServer title event, so without this the
    /// title has to be re-read from AX on every order-in, every order-out and every switcher show, and a
    /// title that changes between two shows is simply stale.
    ///
    /// It REPLACES per-app polling rather than adding to it, and was measured to register on every app that
    /// owns user-facing windows.
    case titleChanged
    /// **The app naming its own new window.** The WindowServer's 811 is always first (measured 11/11 on real
    /// apps, by 36-597ms), so 811 remains the primary discovery trigger. AX creation carries what 811 cannot:
    /// a live `AXUIElement` for the window, which saves the `kAXWindows` acquisition round trip.
    ///
    /// It means "an AXWindow element came into existence", NOT "a window was created": it also fires when a
    /// retained window is shown again (where the WindowServer emits only an order-in) and when a background
    /// tab is selected for the first time. Every consumer must be idempotent for an already-tracked wid.
    case windowCreated
    /// **The app saying one of its windows is gone.** The only prompt signal for the four close shapes the
    /// WindowServer cannot report: closed while minimized, while the app is hidden, while on another Space,
    /// or as a background tab. Measured at ~175ms on 11 real closes across 6 apps, where WindowServer 816
    /// covers only the on-screen case and 804 arrives 57-231s later.
    ///
    /// The notification's element is already dead, so `_AXUIElementGetWindow` cannot name it; it is matched
    /// against the cached elements instead (`AxObserverRegistry.trackedElements`). An unmatched delivery is
    /// dropped before any attribute read, which is what makes the known bursts (Finder: 16 in one millisecond,
    /// all sub-window elements) free.
    case elementDestroyed
}

extension AxNotificationCapability {
    /// Names the capability in scheduler keys, logs, and the `source` passed with an observed element.
    var logName: String {
        switch self {
        case .focusedWindowChanged: return "focusedWindow"
        case .mainWindowChanged: return "mainWindow"
        case .titleChanged: return "titleChanged"
        case .windowCreated: return "windowCreated"
        case .elementDestroyed: return "elementDestroyed"
        }
    }
}

/// What one app's observer is subscribed to, what it is still owed, and when to ask again. All that is owed is asked for
/// in one round, and the rounds share one schedule: an app that is too busy for one notification is too busy for all.
/// See docs/window-tracking/calls.md "Listening to an app".
struct AxSubscriptions: Equatable {
    enum Answer: Equatable {
        case subscribed
        /// The app does not have this notification. It is never asked for again.
        case unsupported
        /// The app is busy, or refuses for now.
        case refused
        /// The element or the observer outlived what it named: every further call through it fails.
        case invalidObserver
    }

    enum Next: Equatable {
        case nothingOwed
        case ask(after: TimeInterval, withNewObserver: Bool)
        /// Until the user comes back to the app, or a wake or an unlock.
        case waitForATrigger(releasesObserver: Bool)
    }

    /// Seconds to wait after each round that left something owed: some 8.5 minutes in all, long enough for a login item
    /// that is still starting. Then no more, so that a silent app costs an idle Mac nothing.
    static let waits: [TimeInterval] = [0.1, 0.2, 0.4, 0.8, 1, 2, 4, 8, 16, 32, 64, 128, 256]

    private(set) var subscribed = Set<AxNotificationCapability>()
    private(set) var owed = Set(AxNotificationCapability.allCases)
    /// The app has granted a notification at least once. A new observer does not take that back.
    private(set) var hasAnswered = false
    /// Never set back, or an app that answers each new observer with a dead element would be asked without end.
    private var failedRounds = 0

    /// A round is over. A notification that is not in `answers` was not asked for, and stays owed.
    mutating func roundEnded(_ answers: [AxNotificationCapability: Answer]) -> Next {
        for (capability, answer) in answers {
            if answer == .subscribed { subscribed.insert(capability) }
            if answer == .subscribed || answer == .unsupported { owed.remove(capability) }
        }
        hasAnswered = hasAnswered || !subscribed.isEmpty
        let needsNewObserver = answers.values.contains(.invalidObserver)
        if needsNewObserver {
            owed.formUnion(subscribed)
            subscribed = []
        }
        guard !owed.isEmpty else { return .nothingOwed }
        failedRounds += 1
        guard failedRounds <= Self.waits.count else { return .waitForATrigger(releasesObserver: needsNewObserver) }
        return .ask(after: Self.waits[failedRounds - 1], withNewObserver: needsNewObserver)
    }
}
