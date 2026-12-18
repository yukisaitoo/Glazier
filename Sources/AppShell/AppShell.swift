import Actions
import AppKit
import Input
import os
import Settings

/// Starts the app and never returns.
@MainActor
public func runApp() -> Never {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    // NSApplication holds its delegate weakly, so this frame keeps it alive for the life of the process.
    app.delegate = delegate
    // No Dock icon and no app menu: the menu bar item is the whole visible surface.
    // Info.plist sets LSUIElement too, so the Dock icon never flashes during launch.
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
    exit(0)
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore(defaults: .standard)
    private let dispatcher = Dispatcher()
    private var hotkeys: HotkeyRegistry?
    private var menuBarItem: MenuBarItem?
    #if DEBUG
    private var controlChannel: ControlChannel?
    private var testRuns = 0
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if runProbeIfRequested() { return }
        dispatcher.setHandler(for: .test) { [weak self] in self?.testRuns += 1 }
        controlChannel = ControlChannel(dispatcher: dispatcher) { [weak self] in self?.testRuns ?? 0 }
        #endif
        hotkeys = registerHotkeys()
        menuBarItem = MenuBarItem(dispatcher: dispatcher)
    }

    private func registerHotkeys() -> HotkeyRegistry {
        let registry = HotkeyRegistry()
        registry.onFire = { [dispatcher] id in
            guard let action = Action(rawValue: id) else { return }
            dispatcher.dispatch(action, from: .hotkey)
        }
        let shortcuts = Action.allCases.compactMap { action in settings.value(action.shortcutKey).map { (action.rawValue, $0) } }
        registry.table = HotkeyTable(Dictionary(uniqueKeysWithValues: shortcuts))
        let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "hotkeys")
        for (id, failure) in registry.failures {
            log.error("\(id, privacy: .public) was not registered: \(String(describing: failure), privacy: .public)")
        }
        log.info("registered \(registry.table.registrable.count - registry.failures.count) of \(registry.table.shortcuts.count) hotkeys")
        return registry
    }

    #if DEBUG
    /// A dev build started with `--probe` runs that one check and quits, with no menu bar item.
    private func runProbeIfRequested() -> Bool {
        do {
            guard let command = try ProbeCommand.parse(CommandLine.arguments) else { return false }
            Task {
                await ProbeRunner.run(command)
                NSApp.terminate(nil)
            }
        } catch {
            FileHandle.standardError.write(Data("probe: \(error.message)\n".utf8))
            exit(2)
        }
        return true
    }
    #endif
}
