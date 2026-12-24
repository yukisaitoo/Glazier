import AppKit
import DesktopModel

/// The snap preview: a panel that shows, while a window is dragged over a snap area, where the window will land.
/// It sits under the dragged window and over every other, and never takes focus or the pointer.
@MainActor
final class SnapPreviewPanel {
    /// How far inside the layout's frame the preview is drawn, so that its edge shows against the screen's.
    static let inset: CGFloat = 6
    static let fadeIn = 0.12
    static let fadeOut = 0.09

    private let view = SnapPreviewView()
    /// Made at the first preview, so an app that never shows one has no window for it.
    private var panel: NSPanel?
    /// Whether the preview was last asked to show. The panel's own alpha does not say so during a fade.
    /// See docs/research/panels.md "Setting alpha through the animator ends a fade that is under way".
    private var isShown = false

    /// Shows the preview at `frame`, whose origin is at the top left of the main display, under the window with
    /// the number `windowID`.
    func show(_ frame: CGRect, under windowID: CGWindowID) {
        // AppKit measures from the bottom left of the main display, which is the first screen.
        guard let mainHeight = NSScreen.screens.first?.frame.height else { return }
        isShown = true
        let panel = panel ?? makePanel()
        let inside = frame.insetBy(dx: Self.inset, dy: Self.inset)
        panel.setFrame(DesktopDisplay.flipped(inside, mainHeight: mainHeight), display: true)
        // Ordering one window under another only works inside one level. An ordinary window is at the normal level.
        // See docs/research/panels.md "A panel can be ordered directly under another app's window".
        panel.order(.below, relativeTo: Int(windowID))
        fade(to: 1, over: Self.fadeIn)
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        isShown = false
        // A preview shown again before the fade was over stays.
        fade(to: 0, over: Self.fadeOut) { if !self.isShown { panel.orderOut(nil) } }
    }

    private func fade(to alpha: CGFloat, over seconds: Double, then finish: (@MainActor @Sendable () -> Void)? = nil) {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : seconds
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { finish?() }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // The default is true, which would free the panel under ARC's feet if it were ever closed.
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .normal
        // On every Space: a window held at a side edge is carried to the next one, and the preview has to go with it.
        // See docs/research/panels.md "A window on every Space stays on screen through a Space switch".
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary, .canJoinAllSpaces]
        panel.ignoresMouseEvents = true
        // A panel's default is true, and this app is hardly ever the active one.
        // See docs/research/panels.md "A panel hides while its app is not active unless hidesOnDeactivate is false".
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = view
        panel.alphaValue = 0
        self.panel = panel
        return panel
    }
}
