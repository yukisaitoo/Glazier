import AppKit
import DesktopModel

/// The content of a Dock preview: one tile per window that fits, laid out like a switcher tile, then "+N more"
/// for the rest. Its window never has the keyboard, so it takes ordinary mouse events, and the first click acts.
@MainActor
final class DockPreviewView: NSView {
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
    private(set) var hovered: PointerMap.Place = .outside
    private var pointer = PointerPolicy()
    private var isDark = false

    init() {
        super.init(frame: .zero)
        glass.contentView = content
        NativeLook.roundCorners(of: glass, radius: DockPreviewLayout.cornerRadius)
        addSubview(glass)
        content.wantsLayer = true
        hover.delegate = NoAnimationDelegate.shared
        hover.cornerRadius = DockPreviewLayout.tileCornerRadius
        hover.cornerCurve = NativeLook.cornerCurve
        hover.isHidden = true
        content.layer?.addSublayer(hover)
        overflowLabel.font = .systemFont(ofSize: DockPreviewLayout.fontSize)
        overflowLabel.textColor = .secondaryLabelColor
        overflowLabel.alignment = .center
        overflowLabel.isHidden = true
        content.addSubview(overflowLabel)
        // `.activeAlways`: the panel belongs to an app that is never the active one. See docs/research/panels.md
        // "A tracking area that is always active reports the pointer to a panel of an app that is not active".
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Lays out a tile for each of the first windows that fit the room, and the count of the rest. Returns the
    /// size the panel takes and how many windows it shows.
    func show(_ contents: [TileContent], look: TileLook, layout: DockPreviewLayout, room: CGSize) -> (size: CGSize, shownCount: Int) {
        isDark = look.isDark
        let layouts = contents.map { tile in
            layout.tile(
                thumbnailSize: layout.thumbnailSize(windowSize: tile.windowSize), buttons: tile.buttons.count,
                pictureSize: tile.capture.map { layout.pictureSize($0.size, windowSize: tile.windowSize) })
        }
        let grid = layout.grid(widths: layouts.map(\.size.width), widthMax: room.width, heightMax: room.height)
        let origins = Self.centredOrigins(grid, widths: layouts.map(\.size.width))
        let shown = Array(contents.prefix(grid.shownCount))
        withoutAnimation { tiles.show(shown, layouts, at: origins, look, in: content.layer) }
        let placed = shown.indices.map { PointerMap.Tile(shown[$0], layouts[$0], at: origins[$0]) }
        let size = CGSize(width: grid.layout.maxX, height: grid.layout.maxY)
        setFrameSize(size)
        glass.frame = bounds
        content.frame = bounds
        map = PointerMap(isOpen: true, panel: bounds, viewport: bounds, scrollOffset: 0, tiles: placed)
        showOverflow(grid.hiddenCount, at: origins.last, tileHeight: layout.tileHeight)
        toolTips.show(shown, layouts, at: origins, look)
        hoverUnderPointer()
        return (size, grid.shownCount)
    }

    /// Lets go of every tile's images and of what the pointer was on. No mouse-exit comes once the panel is out.
    func clear() {
        withoutAnimation { tiles.forEach { $0.clear() } }
        toolTips.clear()
        (map, hovered, pointer, hover.isHidden) = (PointerMap(), .outside, PointerPolicy(), true)
    }

    /// Where the tiles go, and after them the count of the rest, with each row in the middle of the panel as in the
    /// switcher.
    private static func centredOrigins(_ grid: DockPreviewLayout.Grid, widths: [CGFloat]) -> [CGPoint] {
        let slots = Array(widths.prefix(grid.shownCount)) + (grid.hiddenCount > 0 ? [DockPreviewLayout.overflowTileWidth] : [])
        return grid.layout.centredOrigins(widths: slots, padding: DockPreviewLayout.gridPadding, within: grid.layout.maxX)
    }

    private func showOverflow(_ hiddenCount: Int, at origin: CGPoint?, tileHeight: CGFloat) {
        overflowLabel.isHidden = hiddenCount == 0
        guard hiddenCount > 0, let origin else { return }
        overflowLabel.stringValue = "+\(hiddenCount) more"
        let height = overflowLabel.fittingSize.height
        overflowLabel.frame = CGRect(
            x: origin.x, y: origin.y + (tileHeight - height) / 2,
            width: DockPreviewLayout.overflowTileWidth, height: height)
    }

    /// Tiles move under a pointer that is still when they are laid out again, and when the panel moves.
    func hoverUnderPointer() {
        showHover(under: window?.convertPoint(fromScreen: NSEvent.mouseLocation))
    }

    /// The tile under the pointer is filled as the switcher's selected one is, since a click picks it and nothing else is
    /// selected here. It has its buttons in colour, and the button under the pointer shows its symbol. `point` is in the
    /// window's coordinates, nil for a pointer that has left.
    private func showHover(under point: CGPoint?) {
        hovered = point.map { map.place(of: content.convert($0, from: nil)) } ?? .outside
        let (windowID, button) = (hovered.windowID, hovered.command)
        withoutAnimation {
            for (tile, placed) in zip(tiles, map.tiles) {
                tile.showButtons(isActive: placed.windowID == windowID, hovered: placed.windowID == windowID ? button : nil)
            }
            guard let frame = map.tiles.first(where: { $0.windowID == windowID })?.frame else { return hover.isHidden = true }
            hover.backgroundColor = NativeLook.selectionFill(isDark: isDark)
            hover.frame = frame
            hover.isHidden = false
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A pointer that comes in and stops at once may send nothing more.
    override func mouseEntered(with event: NSEvent) { showHover(under: event.locationInWindow) }

    override func mouseMoved(with event: NSEvent) { showHover(under: event.locationInWindow) }

    override func mouseExited(with event: NSEvent) { showHover(under: nil) }

    /// Taken here, so that the button coming up is this view's too.
    override func mouseDown(with event: NSEvent) { take(.down(.left), event) }

    override func mouseUp(with event: NSEvent) { take(.up(.left), event) }

    private func take(_ press: PointerPolicy.Event, _ event: NSEvent) {
        switch pointer.handle(press, at: content.convert(event.locationInWindow, from: nil), map: map).effect {
        case .pick(let windowID): onPick(windowID)
        case .command(let command, let windowID): onCommand(command, windowID)
        // A preview goes by the pointer leaving it or a press elsewhere, which `DockPreviews` hears of.
        case .close, nil: break
        }
    }
}
