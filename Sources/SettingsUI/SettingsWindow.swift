import AppKit
import SwiftUI

/// The window that holds `SettingsView`. Made on first use and reused.
@MainActor
public final class SettingsWindow {
    public let model = SettingsModel()

    private var window: NSWindow?

    public init() {}

    /// Shows the window, or brings it forward if it is open behind another.
    public func show() {
        let window = window ?? makeWindow()
        // An accessory app is never frontmost by itself, so the window would open behind other apps.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Puts the window on screen behind every other window, without making the app active.
    /// For capturing it in a live check. Returns its window number.
    public func showAtBack() -> Int {
        let window = window ?? makeWindow()
        window.orderBack(nil)
        return window.windowNumber
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.title = "Glazier Settings"
        // The default is true, which would free the window when it closes, and it is shown again later.
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        return window
    }
}
