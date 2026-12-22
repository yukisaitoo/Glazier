import Actions
import AppKit
import Settings

@MainActor
final class MenuBarItem: NSObject {
    /// One row of the menu.
    enum Entry: Equatable {
        case finishSetup
        case allowScreenRecording
        case about
        case settings
        case quit
        case separator
        #if DEBUG
        case testAction
        #endif

        var title: String {
            switch self {
            case .finishSetup: "Finish Setting Up Glazier…"
            case .allowScreenRecording: "Allow Screen Recording for Window Previews…"
            case .about: "About Glazier"
            case .settings: "Settings…"
            case .quit: "Quit Glazier"
            case .separator: ""
            #if DEBUG
            case .testAction: Action.test.title
            #endif
            }
        }
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let dispatcher: Dispatcher
    private let showSetup: () -> Void
    private let showAbout: () -> Void
    private let hidesTestAction: Bool
    /// Called for the menu's offer to allow Screen Recording.
    var allowScreenRecording: () -> Void = {}

    static let isShownKey = SettingKey(.general, "showsMenuBarItem", default: true)

    /// With the item hidden, opening the app again is the way back to Settings.
    var isShown: Bool {
        get { statusItem.isVisible }
        set { statusItem.isVisible = newValue }
    }

    /// Whether the menu offers to open onboarding. True while a permission the app needs is missing.
    var offersSetup = false {
        didSet { fillMenu() }
    }

    /// Whether the menu offers to allow Screen Recording. True while the app runs without it: the window switcher
    /// then shows app icons where pictures of the windows would be.
    var offersScreenRecording = false {
        didSet { fillMenu() }
    }

    /// `hidesTestAction` leaves the dev build's test action out, so the menu reads as a release build's does.
    init(dispatcher: Dispatcher, showSetup: @escaping () -> Void, showAbout: @escaping () -> Void, hidesTestAction: Bool = false) {
        self.dispatcher = dispatcher
        self.showSetup = showSetup
        self.showAbout = showAbout
        self.hidesTestAction = hidesTestAction
        super.init()
        statusItem.button?.image = MenuBarGlyph.image
        statusItem.menu = NSMenu()
        fillMenu()
    }

    /// The menu from top to bottom.
    nonisolated static func entries(offersSetup: Bool, offersScreenRecording: Bool = false, hidesTestAction: Bool = false) -> [Entry] {
        // Setup asks for Screen Recording too, so its line stands for both.
        var entries: [Entry] = offersSetup ? [.finishSetup, .separator] : offersScreenRecording ? [.allowScreenRecording, .separator] : []
        entries += [.about, .separator, .settings]
        #if DEBUG
        if !hidesTestAction { entries.append(.testAction) }
        #endif
        return entries + [.separator, .quit]
    }

    private func fillMenu() {
        let entries = Self.entries(offersSetup: offersSetup, offersScreenRecording: offersScreenRecording, hidesTestAction: hidesTestAction)
        statusItem.menu?.items = entries.map { entry in
            switch entry {
            case .finishSetup: item(entry, #selector(finishSetup))
            case .allowScreenRecording: item(entry, #selector(askForScreenRecording))
            case .about: item(entry, #selector(openAbout))
            case .settings: item(entry, #selector(openSettings), key: ",")
            case .quit: item(entry, #selector(quit), key: "q")
            case .separator: .separator()
            #if DEBUG
            case .testAction: item(entry, #selector(runTestAction))
            #endif
            }
        }
    }

    private func item(_ entry: Entry, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: entry.title, action: action, keyEquivalent: key)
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

    /// Opens the menu as a click on the item does. It returns when the menu closes.
    func openMenu() {
        statusItem.button?.performClick(nil)
    }
    #endif

    @objc private func openSettings() {
        dispatcher.dispatch(.openSettings, from: .menu)
    }

    @objc private func finishSetup() {
        showSetup()
    }

    @objc private func askForScreenRecording() {
        allowScreenRecording()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
