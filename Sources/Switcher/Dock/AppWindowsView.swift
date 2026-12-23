import AppKit
import DesktopModel

/// The content of a Dock preview: one tile per window that fits, laid out like a switcher tile, then "+N more"
/// for the rest. Its window never has the keyboard, so it takes ordinary mouse events, and the first click acts.
@MainActor
final class AppWindowsView: NSView {
    /// A click on a tile, away from its buttons.
    var onPick: (CGWindowID) -> Void = { _ in }
    /// A click on one of a tile's window buttons.
    var onCommand: (DesktopWindow.Command, CGWindowID) -> Void = { _, _ in }

    private let glass = NSGlassEffectView()
    private let content = FlippedView()
    private let hover = CALayer()
    private lazy var toolTips = TileToolTips(in: content)
    private let overflowLabel = NSTextField(labelWithString: "")
    private var tiles: [TileLayer] = []
    /// Where the tiles and their buttons are, in `content`'s coordinates, for placing the pointer.
    private var map = PointerMap()
    private var hovered: PointerMap.Place = .outside
    private var pressed: PointerMap.Place?
    private var isDark = false

    init() {
        super.init(frame: .zero)
        glass.contentView = content
        glass.cornerRadius = AppWindowsPanelLayout.cornerRadius
        // See docs/research/panels.md "A glass view needs its layer clipped to its corners".
        glass.wantsLayer = true
        glass.layer?.masksToBounds = true
        glass.layer?.cornerCurve = .continuous
        glass.layer?.cornerRadius = AppWindowsPanelLayout.cornerRadius
        addSubview(glass)
        content.wantsLayer = true
        hover.delegate = NoAnimationDelegate.shared
        hover.cornerRadius = AppWindowsPanelLayout.tileCornerRadius
        hover.cornerCurve = NativeLook.cornerCurve
        hover.isHidden = true
        content.layer?.addSublayer(hover)
        overflowLabel.font = .systemFont(ofSize: 12)
        overflowLabel.textColor = .secondaryLabelColor
        overflowLabel.alignment = .center
        overflowLabel.isHidden = true
        content.addSubview(overflowLabel)
        // `.activeAlways`: the panel belongs to an app that is never the active one.
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Lays out a tile for each of the first windows that fit the room, and the count of the rest. Returns the
    /// size the panel takes and how many windows it shows. `windowSizes` has one entry per tile content.
    func show(_ contents: [TileContent], windowSizes: [CGSize?], look: TileLook, room: CGSize) -> (size: CGSize, shownCount: Int) {
        isDark = look.isDark
        let thumbnails = windowSizes.map { AppWindowsPanelLayout.thumbnailSize(windowSize: $0) }
        let layouts = zip(contents, thumbnails).map {
            AppWindowsPanelLayout.tile(thumbnailSize: $1, buttons: $0.buttons.count, hasPicture: $0.capture != nil)
        }
        let grid = AppWindowsPanelLayout.grid(widths: layouts.map(\.size.width), widthMax: room.width, heightMax: room.height)
        let origins = Self.centredOrigins(grid, widths: layouts.map(\.size.width))
        withoutAnimation {
            while tiles.count < grid.shownCount {
                let tile = TileLayer()
                tiles.append(tile)
                content.layer?.addSublayer(tile)
            }
            for (index, tile) in tiles.enumerated() {
                tile.isHidden = index >= grid.shownCount
                guard index < grid.shownCount else { tile.clear(); continue }
                tile.show(contents[index], layouts[index], at: origins[index], look)
            }
        }
        let placed = (0..<grid.shownCount).map { index in
            let origin = origins[index]
            return PointerMap.Tile(
                windowID: contents[index].windowID, frame: CGRect(origin: origin, size: layouts[index].size),
                buttons: zip(contents[index].buttons, layouts[index].buttons).map {
                    PointerMap.Button(command: $0, frame: $1.offsetBy(dx: origin.x, dy: origin.y))
                })
        }
        let size = CGSize(width: grid.layout.maxX, height: grid.layout.maxY)
        setFrameSize(size)
        glass.frame = bounds
        content.frame = bounds
        map = PointerMap(isOpen: true, panel: bounds, viewport: bounds, scrollOffset: 0, tiles: placed)
        showOverflow(grid.hiddenCount, at: origins.last)
        toolTips.show(Array(contents.prefix(grid.shownCount)), layouts, at: origins, look)
        showHover(under: window?.mouseLocationOutsideOfEventStream)
        return (size, grid.shownCount)
    }

    /// Lets go of every tile's images and of what the pointer was on. No mouse-exit comes once the panel is out.
    func clear() {
        withoutAnimation { tiles.forEach { $0.clear() } }
        toolTips.clear()
        (map, hovered, pressed, hover.isHidden) = (PointerMap(), .outside, nil, true)
    }

    /// Where the tiles go, and after them the count of the rest, with each row in the middle of the panel as in the
    /// switcher.
    private static func centredOrigins(_ grid: AppWindowsPanelLayout.Grid, widths: [CGFloat]) -> [CGPoint] {
        let slots = widths.prefix(grid.shownCount) + (grid.hiddenCount > 0 ? [AppWindowsPanelLayout.overflowTileWidth] : [])
        let offsets = TileGridLayout.centeringOffsets(
            rowWidths: grid.layout.rows.map { $0.map { slots[$0] } }, padding: AppWindowsPanelLayout.gridPadding, within: grid.layout.maxX)
        var origins = grid.layout.origins
        for (row, indexes) in grid.layout.rows.enumerated() { indexes.forEach { origins[$0].x += offsets[row] } }
        return origins
    }

    private func showOverflow(_ hiddenCount: Int, at origin: CGPoint?) {
        overflowLabel.isHidden = hiddenCount == 0
        guard hiddenCount > 0, let origin else { return }
        overflowLabel.stringValue = "+\(hiddenCount) more"
        let height = overflowLabel.fittingSize.height
        overflowLabel.frame = CGRect(
            x: origin.x, y: origin.y + (AppWindowsPanelLayout.tileHeight - height) / 2,
            width: AppWindowsPanelLayout.overflowTileWidth, height: height)
    }

    /// The tile under the pointer is filled softly and has its buttons in colour, and the button under it shows
    /// its symbol. `point` is in the window's coordinates, nil for a pointer that has left.
    private func showHover(under point: CGPoint?) {
        hovered = point.map { map.place(of: content.convert($0, from: nil)) } ?? .outside
        let (windowID, button): (CGWindowID?, DesktopWindow.Command?) = switch hovered {
        case .tile(let windowID): (windowID, nil)
        case .button(let command, let windowID): (windowID, command)
        case .outside, .panel: (nil, nil)
        }
        withoutAnimation {
            for (tile, placed) in zip(tiles, map.tiles) {
                tile.showButtons(isActive: placed.windowID == windowID, hovered: placed.windowID == windowID ? button : nil)
            }
            guard let frame = map.tiles.first(where: { $0.windowID == windowID })?.frame else { return hover.isHidden = true }
            hover.backgroundColor = NativeLook.hoverFill(isDark: isDark)
            hover.frame = frame
            hover.isHidden = false
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseMoved(with event: NSEvent) { showHover(under: event.locationInWindow) }

    override func mouseExited(with event: NSEvent) { showHover(under: nil) }

    /// Taken here, so that the button coming up is this view's too.
    override func mouseDown(with event: NSEvent) {
        pressed = map.place(of: content.convert(event.locationInWindow, from: nil))
    }

    /// A press acts only where it began: on the same tile, or the same button.
    override func mouseUp(with event: NSEvent) {
        let place = map.place(of: content.convert(event.locationInWindow, from: nil))
        defer { pressed = nil }
        guard place == pressed else { return }
        switch place {
        case .tile(let windowID): onPick(windowID)
        case .button(let command, let windowID): onCommand(command, windowID)
        case .outside, .panel: break
        }
    }
}
