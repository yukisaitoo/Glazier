import AppKit
import DesktopModel

/// Shows the switcher's panel for a list of windows and keeps the selection: which display, what size, which tile
/// is highlighted. It decides nothing about keys and focuses nothing.
@MainActor
final class SwitcherPresenter {
    var settings: SwitcherSettings
    /// Called with where the panel and its tiles are on screen whenever that changes, and with a closed map when
    /// the panel goes.
    var onPointerMap: (PointerMap) -> Void = { _ in }
    /// Called when the panel is made visible, with how many windows it has and how many pictures it did not wait for.
    var onReveal: (_ windows: Int, _ missingPictures: Int) -> Void = { _, _ in }

    /// The longest the panel waits, invisible, for fresh pictures of the windows in view before it shows with the
    /// pictures it has. One picture lands in about 45 ms, and more take about 40 ms each, so this is room for some
    /// six. See docs/window-tracking/captures.md "Opening the switcher".
    static let longestWait = DispatchTimeInterval.milliseconds(300)

    private let desktop: SwitcherDesktop
    private let grid = TileGridView()
    private let panel: SwitcherPanel
    private let icons = AppIconCache()
    private var list: [DesktopWindow] = []
    private var hasFrontmostApp = true
    private var selection = SwitcherSelection()
    private var metrics: SwitcherMetrics?
    private var display: DesktopDisplay?
    /// The panel's top left corner in the coordinates of a window's frame, which are those of a mouse event.
    private var panelOrigin = CGPoint.zero
    /// True from `show` until the panel is let go.
    private var isShowing = false
    /// Whether the panel can be seen. It is up and invisible while it waits for pictures.
    private var isRevealed = false
    /// The fresh pictures the invisible panel is waiting for.
    private var wait = PreviewWait()

    init(settings: SwitcherSettings, desktop: SwitcherDesktop) {
        (self.settings, self.desktop) = (settings, desktop)
        panel = SwitcherPanel(content: grid)
        icons.onLoad = { [weak self] _, hasIcon in if hasIcon { self?.iconArrived() } }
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
        grid.restHover()
        grid.followSelection()
        // Before `isShowing`: a scroll publishes the pointer map, and the panel's place is still the last opening's.
        grid.scrollToTop()
        (isShowing, isRevealed) = (true, false)
        panel.present(at: fill(windows, hasFrontmostApp: hasFrontmostApp), isDark: isDark)
        revealOnceThePicturesAreFresh()
    }

    /// A window that kept changing while the switcher was closed, as one that plays a video does, would open on the
    /// picture from last time and then jump. So the panel stays invisible until the pictures in view are fresh, or
    /// `longestWait` has passed. It has the keyboard meanwhile. The window the user is on is captured first: it is
    /// the likeliest to have changed, should the time run out.
    private func revealOnceThePicturesAreFresh() {
        let ids = list.map(\.id), selected = selectedWindow?.id
        let order = selected.map { first in [first] + ids.filter { $0 != first } } ?? ids
        let wanted = Self.awaited(grid.tilesInView.map { list[$0] })
        let awaited = desktop.capturePictures(order, wanted).intersection(wanted)
        guard !awaited.isEmpty else { return reveal(missingPictures: 0) }
        wait.begin(Set(awaited.map(PreviewWait.Item.picture)))
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.longestWait) { [number = wait.number] in
            MainActor.assumeIsolated { if self.wait.isOn, self.wait.number == number { self.reveal() } }
        }
    }

    /// The windows among those in view that the panel waits for. Not a minimised one or one of a hidden app: it draws
    /// nothing new that would be missed.
    static func awaited(_ inView: [DesktopWindow]) -> Set<CGWindowID> {
        Set(inView.filter { !$0.isMinimized && !$0.isOfHiddenApp }.map(\.id))
    }

    /// What landed during the wait is taken up now, in the same frame as the panel shows it.
    private func reveal() {
        let missing = wait.missingPictures
        wait.end()
        layOut(list, hasFrontmostApp: hasFrontmostApp)
        reveal(missingPictures: missing)
    }

    private func reveal(missingPictures: Int) {
        isRevealed = true
        publishPointerMap()
        panel.reveal()
        onReveal(list.count, missingPictures)
    }

    /// A new picture of a window has landed. True while the invisible panel waits: it takes the picture up when it
    /// shows, which is at once when this was the last one. False otherwise, and whoever heard of it then shows it by
    /// calling `update` when it suits.
    func pictureArrived(of windowID: CGWindowID) -> Bool {
        guard wait.isOn else { return false }
        if wait.landed(.picture(windowID)) { reveal() }
        return true
    }

    /// A picture the invisible panel may be waiting for will not come.
    func pictureFailed(of windowID: CGWindowID) {
        if wait.landed(.picture(windowID)) { reveal() }
    }

    /// The largest size, in pixels, a tile draws a picture at on any display with the size setting as it is.
    var maxPicturePixelSize: CGSize {
        desktop.displays().reduce(.zero) { largest, display in
            let (box, scale) = (metrics(on: display).pictureBox, display.scale)
            return CGSize(width: max(largest.width, box.width * scale), height: max(largest.height, box.height * scale))
        }
    }

    private func metrics(on display: DesktopDisplay) -> SwitcherMetrics {
        SwitcherMetrics(
            size: settings.size, displaySize: display.frame.size, physicalWidth: Self.physicalWidth(of: display),
            titleHeight: NativeLook.titleHeight(of: TileLook.font(ofSize: settings.size.fontSize)))
    }

    /// Shows another list in the panel that is up, the selection following its window.
    func update(_ windows: [DesktopWindow], hasFrontmostApp: Bool) {
        guard panel.holdsKeyboard else { return }
        layOut(windows, hasFrontmostApp: hasFrontmostApp)
    }

    /// The displays have changed. A panel that is up on one that is gone or has another size or place now moves: to
    /// that display as it is now, or to the one it would open on. False when there is none left to be on.
    func displaysChanged() -> Bool {
        guard isShowing, let display, !desktop.displays().contains(display) else { return true }
        guard let next = desktop.displays().first(where: { $0.id == display.id }) ?? chosenDisplay() else { return false }
        (self.display, metrics) = (next, metrics(on: next))
        update(list, hasFrontmostApp: hasFrontmostApp)
        return true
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
        grid.followSelection()
        grid.select(selection.index, scrollsIntoView: true)
    }

    /// Selects the tile of the window with this ID, as a click on it does. False when the list no longer has it.
    func select(_ windowID: CGWindowID) -> Bool {
        guard let index = list.firstIndex(where: { $0.id == windowID }) else { return false }
        selection.pick(index, in: list)
        grid.select(selection.index, scrollsIntoView: false)
        return true
    }

    /// See `SwitcherSelection.mayAct`.
    var mayActOnSelection: Bool { selection.mayAct(at: ProcessInfo.processInfo.systemUptime) }

    /// Call before a command that may take the selected window out of the list. The selection then stays with
    /// that window, and goes to a neighbour if the window goes. Returns the window, if one is selected.
    func commitToAction(closes: Bool) -> DesktopWindow? {
        selection.commitToAction(in: list, closes: closes, at: ProcessInfo.processInfo.systemUptime)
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

    /// Lays the windows out and puts the panel round them. The panel is centred, so its corner moves when it changes
    /// size, and which tile is under the pointer is only known once it has.
    private func layOut(_ windows: [DesktopWindow], hasFrontmostApp: Bool) {
        panel.place(at: fill(windows, hasFrontmostApp: hasFrontmostApp), isDark: isDark)
        grid.hoverUnderPointer()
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
        // One image per app serves the small icon and the large one, so it is drawn for the large one.
        let side = Int((TileLayout.pictureSize(.icon, metrics).height * display.scale).rounded())
        let awaitsPictures = desktop.capturesPictures()
        let contents = list.map { window in
            let capture = desktop.picture(window.id)
            let picture = Self.picture(capture, windowSize: window.frame?.size, awaitsPictures: awaitsPictures)
            var content = TileContent(
                window, icon: icons.icon(of: window.processID, side: side), picture: picture, capture: capture)
            content.badge = window.dockBadge
            return content
        }
        icons.keep(only: Set(list.map(\.processID)))
        let size = grid.show(contents, TileStyle(metrics: metrics, isDark: isDark, scale: display.scale))
        grid.select(selection.index, scrollsIntoView: !selection.isUsersPick && !grid.isScrolledByUser)
        panelOrigin = Self.origin(ofPanel: size, on: display)
        publishPointerMap()
        return Self.frame(ofPanel: size, on: display)
    }

    /// Without tiles until the panel can be seen, so that a click never acts on a window the user has not been shown.
    private func publishPointerMap() {
        guard isShowing else { return }
        let placed = isRevealed ? list.indices.map {
            PointerMap.Tile(windowID: list[$0].id, frame: grid.grid.frames[$0], buttons: grid.buttons[$0])
        } : []
        onPointerMap(PointerMap(
            isOpen: true, panel: CGRect(origin: panelOrigin, size: grid.frame.size),
            viewport: grid.viewport.offsetBy(dx: panelOrigin.x, dy: panelOrigin.y), scrollOffset: grid.scrollOffset,
            tiles: placed))
    }

    private func iconArrived() {
        update(list, hasFrontmostApp: hasFrontmostApp)
    }

    private func release() {
        list = []
        selection = SwitcherSelection()
        (isShowing, isRevealed) = (false, false)
        wait.end()
        grid.clear()
        onPointerMap(PointerMap())
    }

    private var isDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private func chosenDisplay() -> DesktopDisplay? {
        let displays = desktop.displays()
        // AppKit measures the pointer from the bottom left of the main display, a window's frame from its top left.
        let mainHeight = displays.first?.frame.height ?? 0
        let pointer = CGPoint(x: NSEvent.mouseLocation.x, y: mainHeight - NSEvent.mouseLocation.y)
        // Only with a menu bar on each display does the lit one say anything.
        let displayWithActiveMenuBar = NSScreen.screensHaveSeparateSpaces ? desktop.displayWithActiveMenuBar() : nil
        return SwitcherScreenResolver.display(
            settings.showOn, displays: displays, focusedWindowFrame: desktop.lastFocusedWindow()?.frame, pointer: pointer,
            displayWithActiveMenuBar: displayWithActiveMenuBar)
    }

    /// The display's width in millimetres as it reports it. Nil when it reports none, or one that does not have
    /// the shape of the display: such a report is wrong.
    private static func physicalWidth(of display: DesktopDisplay) -> CGFloat? {
        let size = CGDisplayScreenSize(display.id)
        guard size.width > 0, size.height > 0, display.frame.height > 0,
            abs(display.frame.width / display.frame.height - size.width / size.height) < 0.2 else { return nil }
        return size.width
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
        return DesktopDisplay.flipped(CGRect(origin: origin, size: size), mainHeight: mainHeight)
    }
}
