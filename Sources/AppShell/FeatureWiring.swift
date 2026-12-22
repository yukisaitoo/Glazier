import Actions
import AppKit
import os
import Settings
import Snapping
import Switcher

/// The window switcher.
extension AppDelegate {
    private var switcherLog: Logger { Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher") }

    /// The release build and the dev build share macOS's one switch for Command Tab, so a copy leaves it alone,
    /// and its switcher off, while the other of the two runs.
    private var siblingIsRunning: Bool {
        let sibling = SystemCommandTab.siblingBundleID(of: Bundle.main.bundleIdentifier ?? "")
        return !NSRunningApplication.runningApplications(withBundleIdentifier: sibling).isEmpty
    }

    /// A run that died with Command Tab taken left it dead. Every launch gives it back before anything else.
    func repairSystemCommandTab() {
        guard !siblingIsRunning, !SystemCommandTab.isOn else { return }
        SystemCommandTab.repair()
        switcherLog.info("gave Command Tab back to macOS: an earlier run had left it off")
    }

    func startSwitcher() {
        let switcherSettings = SwitcherSettings(from: settings)
        guard switcherSettings.isEnabled, windowSwitcher == nil, let eventTaps else { return }
        guard !siblingIsRunning else { return switcherLog.error("the other Glazier is running, so the window switcher is off") }
        guard SystemCommandTab.isAvailable else { return switcherLog.error("macOS lacks the call that frees Command Tab") }
        guard let switcher = WindowSwitcher(taps: eventTaps, settings: switcherSettings, desktop: jumpingDesktop) else {
            return switcherLog.error("macOS refused the modifier key tap, so the window switcher is off")
        }
        windowSwitcher = switcher
        switcher.onShortcutOffChanged = { [weak self] in self?.shortcutsChanged() }
        dispatcher.setHandler(for: .showSwitcher) { switcher.triggerPressed() }
        switcherLog.info("window switcher started")
    }

    /// The live desktop, with a pick going to the window's Space first while Space switching is on. The switcher
    /// and its Dock previews both bring a window forward through this.
    private var jumpingDesktop: SwitcherDesktop {
        var desktop = SwitcherDesktop.live
        let focus = desktop.focus
        desktop.focus = { [weak self] windowID, fronted in
            guard let spaceSwitcher = self?.spaceSwitcher else { return focus(windowID, fronted) }
            spaceSwitcher.jump(to: windowID) { focus(windowID, fronted) }
        }
        return desktop
    }

    /// Saves the settings and makes the running app match them: the switcher itself, its hotkey, and whose
    /// Command Tab it is.
    func applySwitcherSettings(_ switcherSettings: SwitcherSettings) {
        switcherSettings.write(to: settings)
        if !switcherSettings.isEnabled, let windowSwitcher {
            windowSwitcher.stop()
            self.windowSwitcher = nil
            dispatcher.removeHandler(for: .showSwitcher)
        }
        windowSwitcher?.update(switcherSettings)
        let wasRunning = windowSwitcher != nil
        if hasStarted { startSwitcher() }
        // The hotkey follows the switcher: registered when it has just started, gone when it has just stopped.
        shortcutsChanged()
        if windowSwitcher == nil { SystemCommandTab.giveBack() } else if !wasRunning { takeSystemCommandTab() }
    }

    /// Takes Command Tab from macOS once the hotkey for it is registered. Without the hotkey the keys stay macOS's.
    func takeSystemCommandTab() {
        guard windowSwitcher != nil else { return }
        if let failure = hotkeys?.failures[Action.showSwitcher.rawValue] {
            let reason = String(describing: failure)
            return switcherLog.error("Command Tab was not registered (\(reason, privacy: .public)), so it stays macOS's")
        }
        let taken = SystemCommandTab.take()
        switcherLog.info("took Command Tab from macOS: \(taken ? "it is off there" : "macOS still answers it", privacy: .public)")
    }
}

/// Window snapping.
extension AppDelegate {
    /// Gives each snapping action its handler, and starts drag to snap if it is on. With snapping off the actions
    /// have no handler, as the Space actions have none with Space switching off.
    func startSnapping() {
        let snapSettings = SnapSettings(from: settings)
        guard snapSettings.isEnabled else { return }
        for action in Action.allCases {
            guard let layout = action.snapLayout else { continue }
            dispatcher.setHandler(for: action) { [weak self] in
                guard let self else { return }
                snapper.press(layout, cyclesSizes: SnapSettings(from: settings).cyclesSizes)
            }
        }
        dragSnapper?.restoresSize = snapSettings.restoresSizeOnDrag
        guard snapSettings.snapsOnDrag, dragSnapper == nil, let eventTaps else { return }
        dragSnapper = DragSnapper(taps: eventTaps, snapper: snapper, restoresSize: snapSettings.restoresSizeOnDrag)
        if dragSnapper == nil {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "snapping")
                .error("macOS refused the mouse tap, so drag to snap is off")
        }
    }

    /// Saves the settings and makes the running app match them: the handlers, the mouse tap and the hotkeys.
    func applySnapSettings(_ snapSettings: SnapSettings) {
        snapSettings.write(to: settings)
        if !snapSettings.isEnabled { Action.allCases.filter { $0.snapLayout != nil }.forEach(dispatcher.removeHandler) }
        if !snapSettings.isEnabled || !snapSettings.snapsOnDrag {
            dragSnapper?.stop()
            dragSnapper = nil
        }
        if hasStarted { startSnapping() }
        shortcutsChanged()
    }
}
