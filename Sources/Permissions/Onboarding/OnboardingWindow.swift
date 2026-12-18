import AppKit
import SwiftUI

/// The window that holds `OnboardingView`. Made once and reused.
@MainActor
public final class OnboardingWindow {
    public var actions = OnboardingView.Actions()

    private var window: NSWindow?
    private var content: NSHostingController<OnboardingView>?

    public init() {}

    public var isVisible: Bool {
        window?.isVisible ?? false
    }

    /// Shows the window, or brings it forward if it is open behind another.
    public func show(accessibility: PermissionStatus, screenRecording: PermissionStatus) {
        let view = OnboardingView(accessibility: accessibility, screenRecording: screenRecording, actions: actions)
        if let content { content.rootView = view } else { makeWindow(showing: view) }
        // An accessory app is never frontmost by itself, so the window would open behind other apps.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Redraws an open window and leaves it where it is in the window order. A reading arrives while the user is
    /// in System Settings granting a permission, and bringing this window forward would take focus from there.
    public func update(accessibility: PermissionStatus, screenRecording: PermissionStatus) {
        guard isVisible else { return }
        content?.rootView = OnboardingView(accessibility: accessibility, screenRecording: screenRecording, actions: actions)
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
