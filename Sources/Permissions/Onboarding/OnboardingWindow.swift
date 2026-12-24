import AppKit
import SwiftUI

/// The window that holds `OnboardingView`. Made once and reused.
@MainActor
public final class OnboardingWindow {
    public var actions = OnboardingView.Actions()
    /// Whether the app's menu bar item is shown. Taken up when the window is next shown or updated.
    public var showsMenuBarItem = true

    private var window: NSWindow?
    private var content: NSHostingController<OnboardingView>?
    private let menuBarGlyph: NSImage?

    /// `menuBarGlyph` is the app's menu bar icon, for the line that says where the app lives.
    public init(menuBarGlyph: NSImage? = nil) {
        self.menuBarGlyph = menuBarGlyph
    }

    public var isVisible: Bool {
        window?.isVisible ?? false
    }

    /// Shows the window, or brings it forward if it is open behind another.
    public func show(accessibility: PermissionStatus, screenRecording: PermissionStatus) {
        let view = view(accessibility: accessibility, screenRecording: screenRecording)
        if let content { content.rootView = view } else { makeWindow(showing: view) }
        // An accessory app is never frontmost by itself, so the window would open behind other apps.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Puts the window in front of the others and leaves the keyboard where it is: the user is in System Settings,
    /// where they have just allowed a permission.
    /// See docs/research/testing-facts.md "A window opened at the back by a background process stays out of the way".
    public func showWithoutFocus(accessibility: PermissionStatus, screenRecording: PermissionStatus) {
        let view = view(accessibility: accessibility, screenRecording: screenRecording)
        if let content { content.rootView = view } else { makeWindow(showing: view) }
        // An open window only comes over from another Space by being taken off screen first.
        // See docs/research/panels.md "A window on one Space moves to the active Space only by being ordered out and in".
        if let window, window.isVisible, !window.isOnActiveSpace { window.orderOut(nil) }
        window?.orderFrontRegardless()
    }

    /// Redraws an open window and leaves it where it is in the window order.
    public func update(accessibility: PermissionStatus, screenRecording: PermissionStatus) {
        guard isVisible else { return }
        content?.rootView = view(accessibility: accessibility, screenRecording: screenRecording)
    }

    private func view(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> OnboardingView {
        OnboardingView(
            accessibility: accessibility, screenRecording: screenRecording, menuBarGlyph: menuBarGlyph, showsMenuBarItem: showsMenuBarItem,
            actions: actions)
    }

    public func close() {
        window?.close()
    }

    private func makeWindow(showing view: OnboardingView) {
        let content = NSHostingController(rootView: view)
        // The window follows the view's height, which changes with the step that is live.
        content.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: content)
        window.styleMask = [.titled, .closable]
        window.title = "Glazier"
        // The default is true, which would free the window when it closes, and it is shown again later.
        window.isReleasedWhenClosed = false
        window.center()
        self.content = content
        self.window = window
    }
}
