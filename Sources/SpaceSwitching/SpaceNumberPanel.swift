import AppKit

/// The Space number box: a small panel in the middle of the screen that shows a Space's number for a moment after
/// a switch. `SpaceNumberPolicy` decides what it does and this carries it out. It never takes focus or the pointer.
@MainActor
public final class SpaceNumberPanel {
    private var policy = SpaceNumberPolicy()
    private var settings: SpaceSettings
    private let view = SpaceNumberView()
    /// Made when the setting is first on, so an app that never shows the box has no window for it.
    private var panel: NSPanel?
    private var timer: Timer?

    public init(settings: SpaceSettings) {
        self.settings = settings
        prepare()
    }

    public func update(_ settings: SpaceSettings) {
        self.settings = settings
        handle(.settingsChanged)
        prepare()
    }

    /// Call when a switch is about to be posted.
    public func switchWillStart() {
        handle(.willSwitch)
    }

    /// Call when a switch has landed on the Space at `index`, counted from the left, starting at 0.
    public func switchDidLand(index: Int, isMissionControlOpen: Bool) {
        handle(.didSwitch(index: index, isMissionControlOpen: isMissionControlOpen))
    }

    private func handle(_ event: SpaceNumberPolicy.Event) {
        guard let effect = policy.effect(of: event, settings: settings) else { return }
        switch effect {
        case .show(let number):
            show(number)
        case .blank:
            view.number = ""
            drawNow()
            startTimer()
        case .hideNow:
            timer?.invalidate()
            setAlpha(0, over: 0)
        case .fadeOut:
            setAlpha(0, over: SpaceNumberPolicy.fadeTime)
        }
    }

    /// Builds the panel and draws it once while invisible, so the first switch does not pay for either.
    /// It is not ordered in: the first `show` does that, on the Space that is active then.
    private func prepare() {
        guard settings.showsNumber, panel == nil else { return }
        let panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // The default is true, which would free the panel under ARC's feet if it were ever closed.
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = collectionBehavior
        panel.ignoresMouseEvents = true
        // A panel's default is true, and this app is never the active one.
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = view
        panel.alphaValue = 0
        self.panel = panel
        drawNow()
    }

    // A window on every Space stays on screen through a switch. One that is not stays on the Space it was shown on.
    // `.fullScreenAuxiliary` lets it show over a full-screen app.
    // See docs/research/panels.md "A window on every Space stays on screen through a Space switch".
    private var collectionBehavior: NSWindow.CollectionBehavior {
        let onOneSpace: NSWindow.CollectionBehavior = [.ignoresCycle, .fullScreenAuxiliary]
        return SpaceNumberPolicy.staysOnAllSpaces(settings) ? onOneSpace.union(.canJoinAllSpaces) : onOneSpace
    }

    private func show(_ number: String) {
        guard let panel else { return }
        timer?.invalidate()
        // A changed collection behaviour only takes effect when the window is ordered in again.
        if panel.collectionBehavior != collectionBehavior {
            panel.orderOut(nil)
            panel.collectionBehavior = collectionBehavior
        }
        view.number = number
        let screens = NSScreen.screens.map(Self.plain)
        if let frame = SpaceNumberLayout.frame(pointer: NSEvent.mouseLocation, screens: screens, fallback: NSScreen.main.map(Self.plain)) {
            panel.setFrameOrigin(frame.origin)
        }
        drawNow()
        setAlpha(1, over: 0)
        // A window left on the Space it was last shown on only moves to the active one by being ordered out and in.
        // See docs/research/panels.md "A window on one Space moves to the active Space only by being ordered out and in".
        if !panel.isOnActiveSpace { panel.orderOut(nil) }
        panel.orderFrontRegardless()
        startTimer()
    }

    private static func plain(_ screen: NSScreen) -> SpaceNumberLayout.Screen {
        SpaceNumberLayout.Screen(frame: screen.frame, visibleFrame: screen.visibleFrame)
    }

    // A window's alpha changes on screen at once, but its views are drawn on the next display pass. Without this the
    // first frame after an alpha change shows what the box held before.
    // See docs/research/panels.md "A view change shows a frame later than an alpha change".
    private func drawNow() {
        guard let panel else { return }
        view.layoutSubtreeIfNeeded()
        panel.display()
        CATransaction.flush()
    }

    // Set through the animator even when there is no time to animate over: that is what ends a fade under way.
    // See docs/research/panels.md "Setting alpha through the animator ends a fade that is under way".
    private func setAlpha(_ alpha: CGFloat, over seconds: TimeInterval) {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            panel.animator().alphaValue = alpha
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: SpaceNumberPolicy.showTime, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.handle(.timerFired) }
        }
        // Common modes: in the default mode alone the timer waits for as long as a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
