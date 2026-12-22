import AppKit
import DesktopModel

/// The panel's content: the glass, and on it the tiles in rows, the highlight of the selected one, and a line of
/// text when there is no window to list. Tiles are made once and reused from one opening to the next.
@MainActor
final class TileGridView: NSView {
    /// The tiles as they are laid out now, for moves by row.
    private(set) var grid = TileRowResolver.Grid()
    /// Called when the tiles have been scrolled, by the user or to bring the selected tile into view.
    var onScroll: () -> Void = {}

    private let glass = NSGlassEffectView()
    private let host = NSView()
    private let scrollView = NSScrollView()
    private let document = FlippedView()
    private let selection = CALayer()
    private let hover = CALayer()
    private var hoverPolicy = HoverPolicy()
    private let emptyLabel = NSTextField(labelWithString: "No windows")
    private var tiles: [TileLayer] = []
    private var isDark = false
    /// Each tile's window buttons, in the document view's coordinates as `grid.frames` are.
    private(set) var buttons: [[PointerMap.Button]] = []
    private var selected: Int?
    private var hovered: Int?
    private var hoveredButton: DesktopWindow.Command?

    init() {
        super.init(frame: .zero)
        // The glass only draws what is inside its content view.
        glass.contentView = host
        glass.cornerRadius = SwitcherMetrics.panelCornerRadius
        // The glass draws a straight outline outside its own rounded shape unless its layer is clipped to the
        // same corners. See docs/research/panels.md "A glass view needs its layer clipped to its corners".
        glass.wantsLayer = true
        glass.layer?.masksToBounds = true
        glass.layer?.cornerCurve = .continuous
        glass.layer?.cornerRadius = SwitcherMetrics.panelCornerRadius
        addSubview(glass)
        document.wantsLayer = true
        scrollView.documentView = document
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScrollElasticity = .none
        scrollView.horizontalScrollElasticity = .none
        host.addSubview(scrollView)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.isHidden = true
        host.addSubview(emptyLabel)
        for highlight in [hover, selection] {
            highlight.delegate = NoAnimationDelegate.shared
            highlight.cornerRadius = SwitcherMetrics.tileCornerRadius
            highlight.cornerCurve = NativeLook.cornerCurve
            highlight.isHidden = true
            document.layer?.addSublayer(highlight)
        }
        // `.activeAlways`: the panel belongs to an app that is never the active one.
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Lays `contents` out as tiles and sizes itself to hold them. Returns that size, which is the panel's.
    @discardableResult
    func show(_ contents: [TileContent], _ style: TileStyle) -> CGSize {
        let metrics = style.metrics
        isDark = style.isDark
        let layouts = contents.map { TileLayout($0.picture, metrics: metrics, buttons: $0.buttons.count) }
        let spacing = SwitcherMetrics.tileSpacing
        let placed = TileGridLayout.compute(TileGridLayout.Input(
            widths: layouts.map(\.size.width), tileHeight: metrics.tileHeight, widthMax: metrics.maxGridWidth, padding: spacing))
        // An empty grid still has a width, for the line of text.
        let gridWidth = placed.maxX == 0 ? min(metrics.maxGridWidth, 320) : min(placed.maxX, metrics.maxGridWidth)
        let gridHeight = min(placed.maxY, metrics.maxGridHeight)
        let offsets = TileGridLayout.centeringOffsets(
            rowWidths: placed.rows.map { $0.map { layouts[$0].size.width } }, padding: spacing, within: gridWidth)
        var frames = zip(placed.origins, layouts).map { CGRect(origin: $0, size: $1.size) }
        for (row, indexes) in placed.rows.enumerated() { indexes.forEach { frames[$0].origin.x += offsets[row] } }
        grid = TileRowResolver.Grid(rows: placed.rows, frames: frames, width: gridWidth)
        buttons = contents.indices.map { index in
            let origin = frames[index].origin
            return zip(contents[index].buttons, layouts[index].buttons).map {
                PointerMap.Button(command: $0, frame: $1.offsetBy(dx: origin.x, dy: origin.y))
            }
        }
        // The tiles have moved: what the pointer is on is worked out afresh below.
        (hovered, hoveredButton, hover.isHidden) = (nil, nil, true)
        withoutAnimation {
            while tiles.count < contents.count {
                let tile = TileLayer()
                tiles.append(tile)
                document.layer?.addSublayer(tile)
            }
            for (index, tile) in tiles.enumerated() {
                tile.isHidden = index >= contents.count
                guard index < contents.count else { tile.clear(); continue }
                tile.show(contents[index], layouts[index], at: frames[index].origin, style)
            }
            arrange(gridSize: CGSize(width: gridWidth, height: gridHeight), documentSize: CGSize(width: gridWidth, height: placed.maxY))
        }
        emptyLabel.isHidden = !contents.isEmpty
        hoverUnderPointer()
        return frame.size
    }

    /// Highlights the tile at `index`, or none. `scrollsIntoView` is for a move by key: the tile is brought into
    /// the part of a long list that shows.
    func select(_ index: Int?, scrollsIntoView: Bool) {
        selected = index.flatMap { grid.frames.indices.contains($0) ? $0 : nil }
        withoutAnimation {
            showButtons()
            guard let index = selected else { return selection.isHidden = true }
            selection.backgroundColor = NativeLook.selectionFill(isDark: isDark)
            selection.frame = grid.frames[index]
            selection.isHidden = false
            if scrollsIntoView { scrollView.contentView.scrollToVisible(grid.frames[index]) }
        }
    }

    /// The window buttons are in colour on the selected tile and on the one under the pointer, and grey on the
    /// rest. The button the pointer is on shows its symbol.
    private func showButtons() {
        for (index, tile) in tiles.enumerated() where index < grid.frames.count {
            tile.showButtons(isActive: index == selected || index == hovered, hovered: index == hovered ? hoveredButton : nil)
        }
    }

    /// The part of this view the tiles show through, measured from its top left corner.
    var viewport: CGRect {
        let frame = scrollView.frame
        return CGRect(x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height)
    }

    /// How far down the tiles are scrolled.
    var scrollOffset: CGFloat { scrollView.contentView.bounds.minY }

    /// The tiles that show now, in whole or in part, as places in the list last shown.
    var tilesInView: [Int] {
        let visible = scrollView.documentVisibleRect
        return grid.frames.indices.filter { grid.frames[$0].intersects(visible) }
    }

    /// Lets go of every tile's images, the largest thing a hidden panel would hold on to.
    func clear() {
        withoutAnimation { tiles.forEach { $0.clear() } }
    }

    /// Lights up the tile at `index`, or none. It is drawn under the selection and is not the selection: a pick
    /// by key still takes the selected tile.
    func hover(_ index: Int?, button: DesktopWindow.Command? = nil) {
        let index = index.flatMap { grid.frames.indices.contains($0) ? $0 : nil }
        guard index != hovered || button != hoveredButton || (index == nil) != hover.isHidden else { return }
        (hovered, hoveredButton) = (index, index == nil ? nil : button)
        withoutAnimation {
            showButtons()
            guard let index else { return hover.isHidden = true }
            hover.backgroundColor = NativeLook.hoverFill(isDark: isDark)
            hover.frame = grid.frames[index]
            hover.isHidden = false
        }
    }

    /// The panel has just shown, or a key has moved the selection: no tile is lit until the pointer has travelled.
    func restHover() {
        hoverPolicy.rest()
        hover(nil)
    }

    override func mouseMoved(with event: NSEvent) {
        // The dead zone is measured on screen: the panel can move under a pointer that is still.
        guard hoverPolicy.moved(to: NSEvent.mouseLocation) else { return }
        hoverUnderPointer()
    }

    override func mouseExited(with event: NSEvent) {
        hover(nil)
    }

    @objc private func scrolled() {
        hoverUnderPointer()
        onScroll()
    }

    /// Tiles move under a pointer that is still when the list is laid out again or scrolled.
    private func hoverUnderPointer() {
        guard hoverPolicy.isAwake, let window else { return }
        let point = document.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let index = document.visibleRect.contains(point) ? grid.frames.firstIndex { $0.contains(point) } : nil
        hover(index, button: index.flatMap { buttons[$0].first { $0.frame.contains(point) }?.command })
    }

    private func arrange(gridSize: CGSize, documentSize: CGSize) {
        let padding = SwitcherMetrics.panelPadding
        setFrameSize(CGSize(width: gridSize.width + padding * 2, height: gridSize.height + padding * 2))
        glass.frame = bounds
        host.frame = bounds
        scrollView.frame = CGRect(origin: CGPoint(x: padding, y: padding), size: gridSize)
        document.setFrameSize(documentSize)
        emptyLabel.sizeToFit()
        emptyLabel.setFrameOrigin(CGPoint(x: bounds.midX - emptyLabel.frame.width / 2, y: bounds.midY - emptyLabel.frame.height / 2))
    }
}
