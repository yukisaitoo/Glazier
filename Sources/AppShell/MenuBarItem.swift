import Actions
import AppKit
import Settings

@MainActor
final class MenuBarItem: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let dispatcher: Dispatcher
    private let showSetup: () -> Void
    private let showAbout: () -> Void
    private let setupItem = NSMenuItem(title: "Finish Setting Up Glazier…", action: #selector(finishSetup), keyEquivalent: "")
    private let setupSeparator = NSMenuItem.separator()

    static let isShownKey = SettingKey(.general, "showsMenuBarItem", default: true)

    /// With the item hidden, opening the app again is the way back to Settings.
    var isShown: Bool {
        get { statusItem.isVisible }
        set { statusItem.isVisible = newValue }
    }

    /// Whether the menu offers to open onboarding. True while a permission the app needs is missing.
    var offersSetup = false {
        didSet { [setupItem, setupSeparator].forEach { $0.isHidden = !offersSetup } }
    }

    init(dispatcher: Dispatcher, showSetup: @escaping () -> Void, showAbout: @escaping () -> Void) {
        self.dispatcher = dispatcher
        self.showSetup = showSetup
        self.showAbout = showAbout
        super.init()
        let image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "Glazier")
        // A template image is tinted by the menu bar, so it follows light, dark and tinted menu bars.
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.menu = makeMenu()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        setupItem.target = self
        [setupItem, setupSeparator].forEach { $0.isHidden = true }
        menu.addItem(setupItem)
        menu.addItem(setupSeparator)
        menu.addItem(item("About Glazier", #selector(openAbout)))
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        #if DEBUG
        menu.addItem(item(Action.test.title, #selector(runTestAction)))
        #endif
        menu.addItem(.separator())
        menu.addItem(item("Quit Glazier", #selector(quit), key: "q"))
        return menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openAbout() {
        showAbout()
    }

    #if DEBUG
    @objc private func runTestAction() {
        dispatcher.dispatch(.test, from: .menu)
    }
    #endif

    @objc private func openSettings() {
        dispatcher.dispatch(.openSettings, from: .menu)
    }

    @objc private func finishSetup() {
        showSetup()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
