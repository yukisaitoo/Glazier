import AppKit
import DesktopModel
import PrivateAPI

/// Shows the switcher's panel for a list of windows and keeps the selection: which display, what size, which tile
/// is highlighted. It decides nothing about keys and focuses nothing.
@MainActor
final class SwitcherPresenter {
    var settings: SwitcherSettings
    /// Called with where the panel and its tiles are on screen whenever that changes, and with a closed map when
    /// the panel goes.
    var onPointerMap: (PointerMap) -> Void = { _ in }

    /// How long the panel waits, invisible, for a fresh picture of the selected window before it shows with
    /// the picture it has. One capture takes about 66 ms.
    /// See docs/research/window-tracking/WindowCaptureSpecs.md "Summon".
    static let pictureWait = DispatchTimeInterval.milliseconds(100)

    private let desktop: SwitcherDesktop
    private let grid = TileGridView()
    private let panel: SwitcherPanel
    private let icons = AppIconCache()
    private var list: [DesktopWindow] = []
    private var hasFrontmostApp = true
    private var selection = SwitcherSelection()
    private var metrics: SwitcherMetrics?
    private var display: DesktopDisplay?
    private var titleHeights: [CGFloat: CGFloat] = [:]
    /// The panel's top left corner in the coordinates of a window's frame, which are those of a mouse event.
    private var panelOrigin = CGPoint.zero
    /// True from `show` until the panel is let go.
    private var isShowing = false
    /// Counts the showings, so that a wait begun in one leaves the next alone.
    private var showing = 0
    /// The window whose fresh picture the invisible panel is waiting for.
    private var awaitedPicture: CGWindowID?

    init(settings: SwitcherSettings, desktop: SwitcherDesktop) {
        (self.settings, self.desktop) = (settings, desktop)
        panel = SwitcherPanel(content: grid)
        icons.onLoad = { [weak self] in self?.iconArrived() }
        grid.onScroll = { [weak self] in self?.publishPointerMap() }
    }

    /// The panel as a window, for telling which keys are meant for it.
    var window: NSWindow { panel }
    var selectedWindow: DesktopWindow? { selection.index.flatMap { list.indices.contains($0) ? list[$0] : nil } }

    /// Puts the panel on screen with the keyboard, on the display the settings ask for, the selection on the
    /// window the user is on.
    func show(_ windows: [DesktopWindow], hasFrontmostApp: Bool) {
        guard let display = chosenDisplay() else { return }
        self.display = display
        metrics = metrics(on: display)
        selection = SwitcherSelection()
        isShowing = true
        showing += 1
        grid.restHover()
        panel.present(at: fill(windows, hasFrontmostApp: hasFrontmostApp), isDark: isDark)
        revealOnceThePictureIsFresh()
    }

    /// A window that kept changing while the switcher was closed would open on the picture from last time and
    /// then jump. The one most likely to have changed is the one the user is on, which is the selected one, so
    /// it is captured first and the panel stays invisible until its picture lands, or `pictureWait` has passed.
    /// The panel has the keyboard meanwhile.
    private func revealOnceThePictureIsFresh() {
        let ids = list.map(\.id), selected = selectedWindow?.id
        let order = selected.map { first in [first] + ids.filter { $0 != first } } ?? ids
        let sent = desktop.capturePictures(order, Set(grid.tilesInView.map { ids[$0] }))
        guard let selected, sent.contains(selected) else { return panel.reveal() }
        awaitedPicture = selected
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pictureWait) { [showing] in
            MainActor.assumeIsolated {
                guard self.isShowing, self.showing == showing, self.awaitedPicture != nil else { return }
                self.awaitedPicture = nil
                self.panel.reveal()
            }
        }
    }

    /// A new picture of a window has landed. True when it was the one the invisible panel waited for: the panel
    /// is then laid out with it and shown at once. False for any other, which whoever heard of it shows by
    /// calling `update` when it suits.
    func pictureArrived(of windowID: CGWindowID) -> Bool {
        guard isShowing, windowID == awaitedPicture else { return false }
        awaitedPicture = nil
        panel.setFrame(fill(list, hasFrontmostApp: hasFrontmostApp), display: true)
        panel.reveal()
        return true
    }

    /// The largest size, in pixels, a picture is drawn at on any display with the size setting as it is: in a
    /// tile of this panel, or in a Dock preview.
    var maxPicturePixelSize: CGSize {
        Desktop.displays.reduce(.zero) { largest, display in
            let (box, preview, scale) = (metrics(on: display).pictureBox, AppWindowsPanelLayout.thumbnailBox, Self.scale(of: display))
            return CGSize(
                width: max(largest.width, max(box.width, preview.width) * scale),
                height: max(largest.height, max(box.height, preview.height) * scale))
        }
    }

    private func metrics(on display: DesktopDisplay) -> SwitcherMetrics {
        SwitcherMetrics(
            size: settings.size, displaySize: display.frame.size, physicalWidth: Self.physicalWidth(of: display),
            titleHeight: titleHeight(for: settings.size))
    }

    /// How many pixels the display has to a point.
    private static func scale(of display: DesktopDisplay) -> CGFloat {
        NSScreen.screens.first { $0.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID == display.id }?
            .backingScaleFactor ?? 2
    }

    /// Shows another list in the panel that is up, the selection following its window.
    func update(_ windows: [DesktopWindow], hasFrontmostApp: Bool) {
        guard panel.holdsKeyboard else { return }
        panel.setFrame(fill(windows, hasFrontmostApp: hasFrontmostApp), display: true)
    }

    func move(_ direction: SwitcherKeyPolicy.Direction, isRepeat: Bool) {
        switch direction {
        case .next: selection.step(by: 1, in: list, isRepeat: isRepeat)
        case .previous: selection.step(by: -1, in: list, isRepeat: isRepeat)
        case .rowAbove, .rowBelow:
            guard let from = selection.index, let target = TileRowResolver.index(
                from: from, rowStep: direction == .rowBelow ? 1 : -1, in: grid.grid, wraps: !isRepeat) else { return }
            selection.pick(target, in: list)
        }
        grid.restHover()
        grid.select(selection.index, scrollsIntoView: true)
    }

    /// Selects the tile of the window with this ID, as a click on it does. False when the list no longer has it.
    func select(_ windowID: CGWindowID) -> Bool {
        guard let index = list.firstIndex(where: { $0.id == windowID }) else { return false }
        selection.pick(index, in: list)
        grid.select(selection.index, scrollsIntoView: false)
        return true
    }

    /// Call before a command that may take the selected window out of the list. The selection then stays with
    /// that window, and goes to a neighbour chosen now if the window goes. Returns the window, if one is selected.
    func commitToAction(closesOneTab: Bool) -> DesktopWindow? {
        selection.commitToAction(in: list, closesOneTab: closesOneTab)
        return selectedWindow
    }

    /// The listed window with this ID, if the list still has it.
    func window(_ windowID: CGWindowID) -> DesktopWindow? {
        list.first { $0.id == windowID }
    }

    func hide() {
        panel.dismiss()
        release()
    }

    /// Hides the panel and keeps the keyboard until the returned closure runs: see `SwitcherPanel.dismissOnceFronted`.
    func hideOnceFronted() -> @MainActor () -> Void {
        let fronted = panel.dismissOnceFronted()
        release()
        return fronted
    }

    /// The windows as tiles, laid out, with the selection brought in line. Returns the panel's frame in AppKit's
    /// coordinates.
    private func fill(_ windows: [DesktopWindow], hasFrontmostApp: Bool) -> NSRect {
        guard let metrics, let display else { return panel.frame }
        // The panel is a window of this app, and must never list itself.
        list = windows.filter { $0.id != CGWindowID(panel.windowNumber) }
        // The badges are read again while the panel is up, at most once a second. A changed one comes back as a
        // change to the windows.
        desktop.refreshDockBadges()
        self.hasFrontmostApp = hasFrontmostApp
        selection.reconcile(with: list, hasFrontmostApp: hasFrontmostApp)
        let scale = Self.scale(of: display)
        // One image per app serves the small icon and the large one, so it is drawn for the large one.
        let side = Int((TileLayout.pictureSize(.icon, metrics).height * scale).rounded())
        let awaitsPictures = desktop.capturesPictures()
        let contents = list.map { window in
            let capture = desktop.picture(window.id)
            return TileContent(
                windowID: window.id, title: window.title, icon: icons.icon(of: window.processID, side: side),
                picture: Self.picture(capture, windowSize: window.frame?.size, awaitsPictures: awaitsPictures),
                capture: capture, isDimmed: window.isMinimized || window.isOfHiddenApp, appName: window.appName, badge: window.dockBadge,
                buttons: DesktopWindow.Command.allCases.filter(window.offeredCommands.contains), isFullscreen: window.isFullscreen)
        }
        icons.keep(only: Set(list.map(\.processID)))
        let size = grid.show(contents, TileStyle(metrics: metrics, isDark: isDark, scale: scale))
        grid.select(selection.index, scrollsIntoView: !selection.isUsersPick)
        panelOrigin = Self.origin(ofPanel: size, on: display)
        publishPointerMap()
        return Self.frame(ofPanel: size, on: display)
    }

    private func publishPointerMap() {
        guard isShowing else { return }
        onPointerMap(PointerMap(
            isOpen: true, panel: CGRect(origin: panelOrigin, size: grid.frame.size),
            viewport: grid.viewport.offsetBy(dx: panelOrigin.x, dy: panelOrigin.y), scrollOffset: grid.scrollOffset,
            tiles: list.indices.map { PointerMap.Tile(windowID: list[$0].id, frame: grid.grid.frames[$0], buttons: grid.buttons[$0]) }))
    }

    private func iconArrived() {
        guard panel.holdsKeyboard else { return }
        panel.setFrame(fill(list, hasFrontmostApp: hasFrontmostApp), display: true)
    }

    private func release() {
        list = []
        selection = SwitcherSelection()
        isShowing = false
        awaitedPicture = nil
        grid.clear()
        onPointerMap(PointerMap())
    }

    private var isDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private func chosenDisplay() -> DesktopDisplay? {
        let displays = Desktop.displays
        // AppKit measures the pointer from the bottom left of the main display, a window's frame from its top left.
        let mainHeight = displays.first?.frame.height ?? 0
        let pointer = CGPoint(x: NSEvent.mouseLocation.x, y: mainHeight - NSEvent.mouseLocation.y)
        return SwitcherScreenResolver.display(
            settings.showOn, displays: displays, focusedWindowFrame: Desktop.lastFocusedWindow()?.frame, pointer: pointer,
            displayWithActiveMenuBar: Self.displayWithActiveMenuBar(among: displays))
    }

    /// One round trip to the window server. Nil when macOS lacks the call, or names no display that is listed.
    private static func displayWithActiveMenuBar(among displays: [DesktopDisplay]) -> CGDirectDisplayID? {
        guard displays.count > 1, MenuBarDisplayCallIsAvailable(),
            let active = CGSCopyActiveMenuBarDisplayIdentifier(CGSMainConnectionID()) as String? else { return nil }
        return displays.first { display in
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(display.id)?.takeRetainedValue() else { return false }
            return CFUUIDCreateString(nil, uuid) as String? == active
        }?.id
    }

    /// The display's width in millimetres as it reports it. Nil when it reports none, or one that does not have
    /// the shape of the display: such a report is wrong.
    private static func physicalWidth(of display: DesktopDisplay) -> CGFloat? {
        let size = CGDisplayScreenSize(display.id)
        guard size.width > 0, size.height > 0, display.frame.height > 0,
            abs(display.frame.width / display.frame.height - size.width / size.height) < 0.2 else { return nil }
        return size.width
    }

    /// One line of the title's font. It depends on the font alone, never on a title.
    private func titleHeight(for size: SwitcherMetrics.Size) -> CGFloat {
        let fontSize = size.fontSize
        if let known = titleHeights[fontSize] { return known }
        let height = NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: fontSize, weight: .medium)).rounded(.up)
        titleHeights[fontSize] = height
        return height
    }

    /// What a tile shows under its title: the picture when there is one, the app icon in a box of the window's
    /// shape while one is to come, and else the app icon alone.
    static func picture(_ capture: DesktopPicture?, windowSize: CGSize?, awaitsPictures: Bool) -> TileLayout.Picture {
        if let capture { return .captured(capture.size) }
        guard awaitsPictures, let windowSize, windowSize.width > 0, windowSize.height > 0 else { return .icon }
        return .awaited(windowSize: windowSize)
    }

    /// The top left corner of the panel centred on the display's visible part, in the display's own coordinates.
    static func origin(ofPanel size: CGSize, on display: DesktopDisplay) -> CGPoint {
        let visible = display.visibleFrame
        return CGPoint(
            x: visible.minX + max(0, visible.width - size.width) / 2, y: visible.minY + max(0, visible.height - size.height) / 2)
    }

    /// The panel centred on the display's visible part, in AppKit's coordinates. `display` is in the coordinates
    /// of a window's frame, origin at the top left of the main display.
    static func frame(ofPanel size: CGSize, on display: DesktopDisplay, mainHeight: CGFloat? = nil) -> NSRect {
        let origin = origin(ofPanel: size, on: display)
        let mainHeight = mainHeight ?? NSScreen.screens.first?.frame.height ?? display.frame.height
        return NSRect(x: origin.x, y: mainHeight - origin.y - size.height, width: size.width, height: size.height)
    }
}
