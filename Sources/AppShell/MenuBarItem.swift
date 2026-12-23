import Actions
import AppKit
import Permissions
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

        var title: String {
            switch self {
            case .finishSetup: "Finish Setting Up Glazier…"
            case .allowScreenRecording: "Allow Window Previews…"
            case .about: "About Glazier"
            case .settings: "Settings…"
            case .quit: "Quit Glazier"
            case .separator: ""
            }
        }
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let dispatcher: Dispatcher
    private let showSetup: () -> Void
    private let showAbout: () -> Void
    private let allowScreenRecording: () -> Void

    static let isShownKey = SettingKey(.general, "showsMenuBarItem", default: true)

    /// With the item hidden, opening the app again is the way back to Settings.
    var isShown: Bool {
        get { statusItem.isVisible }
        set { statusItem.isVisible = newValue }
    }

    /// Whether the menu offers to open onboarding. True while setup is unfinished: no feature has started in this run.
    var offersSetup = false {
        didSet { fillMenu() }
    }

    /// Whether the menu offers to allow Screen Recording. True when it was taken away from the running app: app
    /// icons then stand where pictures of the windows would be.
    var offersScreenRecording = false {
        didSet { fillMenu() }
    }

    init(
        dispatcher: Dispatcher, showSetup: @escaping () -> Void, showAbout: @escaping () -> Void,
        allowScreenRecording: @escaping () -> Void
    ) {
        self.dispatcher = dispatcher
        self.showSetup = showSetup
        self.showAbout = showAbout
        self.allowScreenRecording = allowScreenRecording
        super.init()
        statusItem.button?.image = MenuBarGlyph.image
        statusItem.menu = NSMenu()
        fillMenu()
    }

    /// Which of its two offers the menu makes.
    nonisolated static func offers(hasStarted: Bool, screenRecording: PermissionStatus) -> (setup: Bool, screenRecording: Bool) {
        (setup: !hasStarted, screenRecording: hasStarted && screenRecording != .granted)
    }

    /// The menu from top to bottom.
    nonisolated static func entries(offersSetup: Bool, offersScreenRecording: Bool = false) -> [Entry] {
        // Setup asks for Screen Recording too, so its line stands for both.
        let entries: [Entry] = offersSetup ? [.finishSetup, .separator] : offersScreenRecording ? [.allowScreenRecording, .separator] : []
        return entries + [.about, .separator, .settings, .separator, .quit]
    }

    private func fillMenu() {
        let entries = Self.entries(offersSetup: offersSetup, offersScreenRecording: offersScreenRecording)
        statusItem.menu?.items = entries.map { entry in
            switch entry {
            case .finishSetup: item(entry, #selector(finishSetup))
            case .allowScreenRecording: item(entry, #selector(askForScreenRecording))
            case .about: item(entry, #selector(openAbout))
            case .settings: item(entry, #selector(openSettings), key: ",")
            case .quit: item(entry, #selector(quit), key: "q")
            case .separator: .separator()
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
