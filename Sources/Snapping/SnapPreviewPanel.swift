import AppKit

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

    /// Shows the preview at `frame`, whose origin is at the top left of the main display, under the window with
    /// the number `windowID`.
    func show(_ frame: CGRect, under windowID: CGWindowID) {
        // AppKit measures from the bottom left of the main display, which is the first screen.
        guard let mainHeight = NSScreen.screens.first?.frame.height else { return }
        let panel = panel ?? makePanel()
        let inside = frame.insetBy(dx: Self.inset, dy: Self.inset)
        panel.setFrame(NSRect(x: inside.minX, y: mainHeight - inside.maxY, width: inside.width, height: inside.height), display: true)
        // Ordering one window under another only works inside one level. An ordinary window is at the normal level.
        panel.order(.below, relativeTo: Int(windowID))
        fade(to: 1, over: Self.fadeIn)
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        fade(to: 0, over: Self.fadeOut) { panel.orderOut(nil) }
    }

    private func fade(to alpha: CGFloat, over seconds: Double, then finish: (@MainActor @Sendable () -> Void)? = nil) {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : seconds
            panel.animator().alphaValue = alpha
        } completionHandler: {
            // A preview shown again before the fade was over stays.
            MainActor.assumeIsolated { if panel.alphaValue == alpha { finish?() } }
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
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        // A panel's default is true, and this app is never the active one.
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = view
        panel.alphaValue = 0
        self.panel = panel
        return panel
    }
}
