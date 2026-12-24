import AppKit
import Observation
import SwiftUI

/// The settings window: a sidebar of pages that runs the full height of the window, as System Settings has, and
/// the chosen page beside it. Made on first use and reused.
@MainActor
public final class SettingsWindow: NSObject, NSToolbarDelegate, NSWindowDelegate {
    static let sidebarWidth: CGFloat = 200
    static let size = NSSize(width: 700, height: 440)

    public let model = SettingsModel()
    /// Called each time the window gets the keyboard, as it does when the user comes back to it from another app.
    public var onBecomeKey: () -> Void = {}

    /// Nil until the window is first shown.
    public private(set) var window: NSWindow?

    /// Shows the window, or brings it forward if it is open behind another.
    public func show() {
        let window = window ?? makeWindow()
        // An accessory app is never frontmost by itself, so the window would open behind other apps.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
    /// Puts the window on screen behind every other window, without making the app active.
    /// For capturing it in a live check. Returns its window number.
    public func showAtBack() -> Int {
        let window = window ?? makeWindow()
        window.orderBack(nil)
        return window.windowNumber
    }
    #endif

    private func makeWindow() -> NSWindow {
        // An AppKit split view, not a NavigationSplitView: only AppKit's can be told that its sidebar never
        // collapses and never resizes. See docs/research/ui-and-build.md "A NavigationSplitView sidebar can always be dragged shut".
        let split = FixedSplitViewController()
        let sidebar = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: SettingsSidebar(model: model)))
        sidebar.canCollapse = false
        (sidebar.minimumThickness, sidebar.maximumThickness) = (Self.sidebarWidth, Self.sidebarWidth)
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(NSSplitViewItem(viewController: NSHostingController(rootView: SettingsPageView(model: model))))
        let window = NSWindow(contentViewController: split)
        // Full-size content lets the sidebar run up behind the close button.
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        // A window only draws its title beside the sidebar, over the page, when it has a toolbar that holds
        // the sidebar's tracking separator.
        // See docs/research/ui-and-build.md "An AppKit split view gives a full-height sidebar that can be fixed open".
        let toolbar = NSToolbar(identifier: "settings")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.setContentSize(Self.size)
        // The default is true, which would free the window when it closes, and it is shown again later.
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        titleFollowsPage()
        return window
    }

    public func windowDidBecomeKey(_ notification: Notification) {
        onBecomeKey()
    }

    /// Names the window after the chosen page, now and each time the page changes.
    private func titleFollowsPage() {
        window?.title = withObservationTracking { model.page.title } onChange: { [weak self] in
            // onChange runs before the new value is set, so read it on the next turn of the main actor.
            Task { @MainActor in self?.titleFollowsPage() }
        }
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }
}

/// A split view whose divider cannot be dragged and shows no resize cursor.
private final class FixedSplitViewController: NSSplitViewController {
    // The effective rect is where a press starts a drag and where the pointer becomes a resize cursor.
    override func splitView(
        _ splitView: NSSplitView, effectiveRect proposedEffectiveRect: NSRect, forDrawnRect drawnRect: NSRect, ofDividerAt dividerIndex: Int
    ) -> NSRect {
        // AppKit requires an override of this method to call super, even though the answer is not used.
        // See docs/research/ui-and-build.md "An AppKit split view gives a full-height sidebar that can be fixed open".
        _ = super.splitView(splitView, effectiveRect: proposedEffectiveRect, forDrawnRect: drawnRect, ofDividerAt: dividerIndex)
        return .zero
    }
}
