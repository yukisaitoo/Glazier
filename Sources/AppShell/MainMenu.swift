import AppKit

/// The app's main menu. An accessory app never shows it, but AppKit looks in it for the keys of the window in
/// front: without it Command W and Command M do nothing in the settings and setup windows. It has no Quit, so that
/// Command Q pressed there out of habit does not switch every feature off. The switcher's own keys never get here:
/// `KeyMonitor` takes them first.
@MainActor
enum MainMenu {
    /// `openSettings` is sent to `target`. The other items have none, so they go to the window in front.
    static func make(target: AnyObject, openSettings: Selector) -> NSMenu {
        let items = NSMenu()
        items.addItem(withTitle: "Settings…", action: openSettings, keyEquivalent: ",").target = target
        items.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        items.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m")
        let holder = NSMenuItem()
        holder.submenu = items
        let menu = NSMenu()
        menu.addItem(holder)
        return menu
    }
}
