import AppKit

/// The switcher's window. It takes the keyboard without making Glazier the active app, so the app the user is in
/// stays in front until a window is picked. It has no title bar: that is also what keeps window tracking from
/// listing it as a window. See docs/research/panels.md "A non-activating panel takes keys and leaves the front app in front".
@MainActor
final class SwitcherPanel: NSPanel, NSWindowDelegate {
    /// How long a panel that is being let go may hold on to the keyboard while the picked window comes forward.
    static let keyboardHold = DispatchTimeInterval.milliseconds(100)

    /// True from `present` until the panel is let go. While it is, the panel takes the keyboard back when
    /// another window gets it.
    private(set) var holdsKeyboard = false
    /// Counts the times the panel was presented, so that something scheduled for one showing leaves the next alone.
    private var showing = 0

    init(content: NSView) {
        super.init(contentRect: content.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // The default is true, which would free the panel under ARC's feet if it were ever closed.
        isReleasedWhenClosed = false
        isFloatingPanel = true
        animationBehavior = .none
        // A panel's default is true, and this app is hardly ever the active one.
        // See docs/research/panels.md "A panel hides while its app is not active unless hidesOnDeactivate is false".
        hidesOnDeactivate = false
        // The default is false, and this app is never the active one while the panel is up.
        allowsToolTipsWhenApplicationIsInactive = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        // Above menus, so the switcher also shows over one that is open.
        level = .popUpMenu
        // On every Space: one summoned as a Space switch begins would otherwise only come over when it ends.
        collectionBehavior = .canJoinAllSpaces
        setAccessibilitySubrole(.unknown)
        setAccessibilityLabel("Window Switcher")
        alphaValue = 0
        contentView = content
        delegate = self
    }

    override var canBecomeKey: Bool { true }

    /// Puts the panel in front with the keyboard, and invisible: its keys work from this moment, before there is
    /// anything final to look at. `frame` is in AppKit's coordinates.
    func present(at frame: NSRect, isDark: Bool) {
        showing += 1
        holdsKeyboard = true
        alphaValue = 0
        place(at: frame, isDark: isDark)
        makeKeyAndOrderFront(nil)
    }

    /// Both together, because the tiles take the colours of the day at each layout: over glass that kept its old
    /// appearance their titles could not be read.
    func place(at frame: NSRect, isDark: Bool) {
        appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        setFrame(frame, display: true)
    }

    func reveal() {
        alphaValue = 1
    }

    /// Takes the panel off screen and gives the keyboard back to the app in front.
    func dismiss() {
        holdsKeyboard = false
        alphaValue = 0
        orderOut(nil)
    }

    /// Hides the panel at once and keeps the keyboard until the returned closure runs, or `keyboardHold` has passed.
    /// The panel lets go only once the picked window's app is in front: some apps come forward again when they get the
    /// keyboard back, over the window that was picked.
    /// See docs/research/panels.md "A panel that gives the keyboard back too early loses the window that was picked".
    func dismissOnceFronted() -> @MainActor () -> Void {
        holdsKeyboard = false
        alphaValue = 0
        let showing = showing
        let release: @MainActor () -> Void = { [weak self] in
            guard let self, self.showing == showing, isVisible else { return }
            orderOut(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.keyboardHold) { MainActor.assumeIsolated { release() } }
        return release
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        // Taking the keyboard back in the same turn of the run loop is ignored.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if self.holdsKeyboard { self.makeKeyAndOrderFront(nil) }
            }
        }
    }
}
