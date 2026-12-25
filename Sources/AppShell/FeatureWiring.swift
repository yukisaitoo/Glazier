import Actions
import AppKit
import os
import Settings
import SettingsUI
import Snapping
import SpaceSwitching
import Switcher

/// The window switcher and the Dock previews.
extension AppDelegate {
    private var switcherLog: Logger { Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher") }

    /// A run that died with Command Tab taken left it dead. Every launch gives it back before anything else.
    /// Every copy of the app shares macOS's one switch for Command Tab, so a copy leaves it alone, and its
    /// switcher off, while the app runs in another process.
    func repairSystemCommandTab() {
        guard !OtherCopies.includeTheApp, !SystemCommandTab.isOn else { return }
        SystemCommandTab.repair()
        switcherLog.info("gave Command Tab back to macOS: an earlier run had left it off")
    }

    func startSwitcher() {
        let switcherSettings = SwitcherSettings(from: settings)
        guard windowSwitcher == nil else { return }
        startFailures[.switcher] = nil
        guard switcherSettings.isEnabled, let eventTaps else { return }
        guard tracksWindows else {
            startFailures[.switcher] = .missingInMacOS
            return switcherLog.error("windows are not tracked, so the window switcher is off")
        }
        guard !OtherCopies.includeTheApp else {
            startFailures[.switcher] = .otherCopyRunning
            waitForTheOtherCopyToGo()
            return switcherLog.error("the other Glazier is running, so the window switcher is off")
        }
        guard SystemCommandTab.isAvailable else {
            startFailures[.switcher] = .missingInMacOS
            return switcherLog.error("macOS lacks the call that frees Command Tab")
        }
        guard let switcher = WindowSwitcher(taps: eventTaps, settings: switcherSettings, desktop: jumpingDesktop) else {
            startFailures[.switcher] = .refusedByMacOS
            return switcherLog.error("macOS refused the modifier key tap, so the window switcher is off")
        }
        windowSwitcher = switcher
        switcher.onFrontAppGetsCommandTabChanged = { [weak self] in self?.shortcutsChanged() }
        dispatcher.setHandler(for: .showSwitcher) { switcher.triggerPressed() }
        dispatcher.setHandler(for: .showSwitcherBackward) { switcher.backTriggerPressed() }
        switcher.onWillOpen = { [weak self] in self?.dockPreviews?.hide() }
        switcher.onEnded = { [outcomes] in outcomes.switcherEnded($0) }
        switcherLog.info("window switcher started")
    }

    /// Dock previews run with the switcher on or off. They start and stop with their own setting.
    func startDockPreviews() {
        let switcherSettings = SwitcherSettings(from: settings)
        guard dockPreviews == nil else { return }
        startFailures[.dockPreviews] = nil
        guard switcherSettings.showsDockPreviews else { return }
        guard tracksWindows else {
            startFailures[.dockPreviews] = .missingInMacOS
            return switcherLog.error("windows are not tracked, so Dock previews are off")
        }
        guard !OtherCopies.includeTheApp else {
            startFailures[.dockPreviews] = .otherCopyRunning
            waitForTheOtherCopyToGo()
            return switcherLog.error("the other Glazier is running, so Dock previews are off")
        }
        dockPreviews = DockPreviews(settings: switcherSettings, desktop: jumpingDesktop)
        dockPreviews?.onEnded = { [outcomes] in outcomes.dockPreviewEnded($0) }
        dockPreviews?.isSwitcherOpen = { [weak self] in self?.windowSwitcher?.isOpen ?? false }
    }

    /// The copy the app starts to take its own place can be up before the old one has quit.
    private func waitForTheOtherCopyToGo() {
        guard otherCopyWait == nil, !isRelaunching else { return }
        // Not the workspace's notification of an app that quit: it is not posted for an app without a Dock icon.
        // See docs/research/window-tracking-facts.md "An app that has quit is off the list when
        // its removal is announced".
        otherCopyWait = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            Task { @MainActor in self?.startAfterTheOtherCopy() }
        }
        // It may have gone just before the observer was there.
        Task { startAfterTheOtherCopy() }
    }

    private func startAfterTheOtherCopy() {
        guard otherCopyWait != nil, !OtherCopies.includeTheApp else { return }
        otherCopyWait = nil
        switcherLog.info("the other Glazier has quit")
        repairSystemCommandTab()
        startSwitcher()
        startDockPreviews()
        // Registers Command Tab, takes it from macOS and tells the settings window.
        shortcutsChanged()
    }

    /// The live desktop, with a pick going to the window's Space first while Space switching is on. The switcher
    /// and the Dock previews both bring a window forward through this.
    private var jumpingDesktop: SwitcherDesktop {
        var desktop = SwitcherDesktop.live
        let focus = desktop.focus
        desktop.focus = { [weak self] windowID, fronted in
            guard let spaceSwitcher = self?.spaceSwitcher else { return focus(windowID, fronted) }
            spaceSwitcher.jump(to: windowID) { focus(windowID, fronted) }
        }
        return desktop
    }

    /// Saves the settings and makes the running app match them: the Dock previews, the switcher itself, its hotkey,
    /// and whose Command Tab it is.
    func applySwitcherSettings(_ switcherSettings: SwitcherSettings) {
        switcherSettings.write(to: settings)
        if !switcherSettings.isEnabled, let windowSwitcher {
            windowSwitcher.stop()
            self.windowSwitcher = nil
            dispatcher.removeHandler(for: .showSwitcher)
            dispatcher.removeHandler(for: .showSwitcherBackward)
        }
        dockPreviews?.update(switcherSettings)
        windowSwitcher?.update(switcherSettings)
        if hasStarted {
            startSwitcher()
            startDockPreviews()
        }
        // The hotkey follows the switcher: registered when it has just started, gone when it has just stopped.
        shortcutsChanged()
    }

    /// Makes macOS's own Command Tab match the switcher's hotkey: see `CommandTabPolicy`. Call it after anything that
    /// registers hotkeys or lets go of them.
    func matchSystemCommandTab() {
        let failure = hotkeys?.failures[Action.showSwitcher.rawValue]
        switch CommandTabPolicy.effect(CommandTabPolicy.Facts(
            isSwitcherRunning: windowSwitcher != nil, hotkeysAreOn: hotkeys?.isPaused == false, hotkeyWasRefused: failure != nil,
            frontAppGetsCommandTab: windowSwitcher?.frontAppGetsCommandTab ?? false,
            isGivenUp: startFailures[.switcher] == .commandTabTaken)) {
        case .nothing:
            break
        case .take:
            startFailures[.switcher] = nil
            let wasOn = SystemCommandTab.isOn, taken = SystemCommandTab.take()
            guard wasOn else { return }
            switcherLog.info("took Command Tab from macOS: \(taken ? "it is off there" : "macOS still answers it", privacy: .public)")
        case .giveBack:
            SystemCommandTab.giveBack()
        case .giveUp:
            SystemCommandTab.giveBack()
            guard startFailures.updateValue(.commandTabTaken, forKey: .switcher) != .commandTabTaken else { return }
            let reason = failure.map { String(describing: $0) } ?? ""
            switcherLog.error("Command Tab was not registered (\(reason, privacy: .public)), so it is macOS's")
        }
    }
}

/// Window snapping.
extension AppDelegate {
    private var snappingLog: Logger { Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "snapping") }

    /// Gives each snapping action its handler, and starts drag to snap if it is on. With snapping off the actions
    /// have no handler, as the Space actions have none with Space switching off.
    func startSnapping() {
        let snapSettings = SnapSettings(from: settings)
        (startFailures[.snapping], startFailures[.dragToSnap]) = (nil, nil)
        guard snapSettings.isEnabled else { return }
        guard tracksWindows else {
            startFailures[.snapping] = .missingInMacOS
            return snappingLog.error("windows are not tracked, so window snapping is off")
        }
        snapper.onSnapped = { [outcomes] in outcomes.snapped($0) }
        for action in Action.allCases {
            guard let layout = action.snapLayout else { continue }
            dispatcher.setHandler(for: action) { [weak self] in
                guard let self else { return }
                snapper.press(layout, cyclesSizes: SnapSettings(from: settings).cyclesSizes)
            }
        }
        guard snapSettings.snapsOnDrag, dragSnapper == nil, let eventTaps else { return }
        dragSnapper = DragSnapper(taps: eventTaps, snapper: snapper)
        if dragSnapper == nil {
            startFailures[.dragToSnap] = .refusedByMacOS
            snappingLog.error("macOS refused the mouse tap, so drag to snap is off")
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

/// Space switching.
extension AppDelegate {
    private var spacesLog: Logger { Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "spaces") }

    func startSpaceSwitching() {
        let spaceSettings = SpaceSettings(from: settings)
        guard spaceSwitcher == nil else { return }
        startFailures[.spaces] = nil
        guard spaceSettings.isEnabled, let eventTaps else { return }
        guard let switcher = SpaceSwitcher(taps: eventTaps, settings: spaceSettings) else {
            startFailures[.spaces] = .refusedByMacOS
            return spacesLog.error("macOS refused the gesture tap, so Space switching is off")
        }
        spaceSwitcher = switcher
        let spaceNumber = spaceNumber
        switcher.onWillSwitch = { spaceNumber.switchWillStart() }
        switcher.onEnded = { [outcomes] in outcomes.spaceSwitchEnded($0) }
        switcher.onDidSwitch = { spaceNumber.switchDidLand(index: $0, isMissionControlOpen: $1, display: $2) }
        dispatcher.setHandler(for: .previousSpace) { switcher.switchSpace(.left) }
        dispatcher.setHandler(for: .nextSpace) { switcher.switchSpace(.right) }
        spacesLog.info("space switching started")
    }

    /// Saves the settings and makes the running app match them: the gesture tap, the two handlers, the Space number
    /// box and the hotkeys.
    func applySpaceSettings(_ spaceSettings: SpaceSettings) {
        spaceSettings.write(to: settings)
        spaceNumber.update(spaceSettings)
        if !spaceSettings.isEnabled, let spaceSwitcher {
            spaceSwitcher.stop()
            self.spaceSwitcher = nil
            dispatcher.removeHandler(for: .previousSpace)
            dispatcher.removeHandler(for: .nextSpace)
        }
        spaceSwitcher?.update(spaceSettings)
        if hasStarted { startSpaceSwitching() }
        shortcutsChanged()
    }
}
