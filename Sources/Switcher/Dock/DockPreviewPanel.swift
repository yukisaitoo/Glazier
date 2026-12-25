import AppKit

/// The window of a Dock preview. It floats above the Dock, never has the keyboard and never makes Glazier the
/// active app, so the app the user is in keeps both. It has no title bar, which is also what keeps window
/// tracking from listing it as a window.
/// See docs/research/panels.md "A panel that never has the keyboard still takes clicks, the first one included".
@MainActor
final class DockPreviewPanel: NSPanel {
    static let fadeInDuration = 0.12

    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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
        // Above the Dock, below the switcher's panel.
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
        setAccessibilitySubrole(.unknown)
        setAccessibilityLabel("Dock Preview")
        contentView = content
    }

    override var canBecomeKey: Bool { false }

    /// On screen and invisible: whoever watches the pointer sees the panel's frame at once, and `fadeIn` shows it.
    func orderFrontInvisible() {
        alphaValue = 0
        orderFrontRegardless()
    }

    func fadeIn() {
        guard isVisible else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeInDuration
            animator().alphaValue = 1
        }
    }
}
