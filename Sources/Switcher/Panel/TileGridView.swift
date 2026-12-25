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
    /// How many tiles are below the part of a long list that shows.
    private let moreLabel = NSTextField(labelWithString: "")
    private(set) var tiles: [TileLayer] = []
    private var isDark = false
    /// Where the tiles and their buttons are, in the document view's coordinates as `grid.frames` are.
    private var placed: [PointerMap.Tile] = []
    private var selected: Int?
    /// Whether the user has scrolled the list since `followSelection`.
    private(set) var isScrolledByUser = false
    private var hovered: Int?
    private var hoveredButton: DesktopWindow.Command?
    private lazy var toolTipSet = TileToolTips(in: document)
    var toolTips: [TileToolTips.ToolTip] { toolTipSet.all }
    private(set) var tileElements: [TileAccessibilityElement] = []

    init() {
        super.init(frame: .zero)
        // The glass only draws what is inside its content view.
        glass.contentView = host
        NativeLook.roundCorners(of: glass, radius: SwitcherMetrics.panelCornerRadius)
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
        moreLabel.textColor = .secondaryLabelColor
        moreLabel.font = .systemFont(ofSize: 12)
        moreLabel.isHidden = true
        host.addSubview(moreLabel)
        for highlight in [hover, selection] {
            highlight.delegate = NoAnimationDelegate.shared
            highlight.cornerRadius = SwitcherMetrics.tileCornerRadius
            highlight.cornerCurve = NativeLook.cornerCurve
            highlight.isHidden = true
            document.layer?.addSublayer(highlight)
        }
        // `.activeAlways`: the panel belongs to an app that is never the active one. See docs/research/panels.md
        // "A tracking area that is always active reports the pointer to a panel of an app that is not active".
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        // Posted for the user's own scrolling only, not for `scrollToVisible`.
        NotificationCenter.default.addObserver(
            self, selector: #selector(userScrolled), name: NSScrollView.didLiveScrollNotification, object: scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Lays `contents` out as tiles and sizes itself to hold them. Returns that size, which is the panel's.
    @discardableResult
    func show(_ contents: [TileContent], _ style: TileStyle) -> CGSize {
        let metrics = style.metrics
        isDark = style.isDark
        let layouts = contents.map { tile in
            let picture = TileLayout.Picture(
                capture: tile.capture?.size, windowSize: tile.windowSize, awaitsPictures: style.awaitsPictures)
            return TileLayout(picture, metrics: metrics, buttons: tile.buttons.count)
        }
        let spacing = SwitcherMetrics.tileSpacing
        let widths = layouts.map(\.size.width)
        let layout = TileGridLayout.compute(TileGridLayout.Input(
            widths: widths, tileHeight: metrics.tileHeight, widthMax: metrics.maxGridWidth, padding: spacing))
        // An empty grid still has a width, for the line of text.
        let gridWidth = layout.maxX == 0 ? min(metrics.maxGridWidth, 320) : min(layout.maxX, metrics.maxGridWidth)
        let gridHeight = min(layout.maxY, metrics.maxGridHeight)
        let origins = layout.centredOrigins(widths: widths, padding: spacing, within: gridWidth)
        placed = contents.indices.map { PointerMap.Tile(contents[$0], layouts[$0], at: origins[$0]) }
        grid = TileRowResolver.Grid(rows: layout.rows, frames: placed.map(\.frame), width: gridWidth)
        toolTipSet.show(contents, layouts, at: origins, style.look)
        describeTiles(contents)
        // The tiles have moved: what the pointer is on is worked out afresh below.
        (hovered, hoveredButton, hover.isHidden) = (nil, nil, true)
        withoutAnimation {
            tiles.show(contents, layouts, at: origins, style.look, in: document.layer)
            arrange(gridSize: CGSize(width: gridWidth, height: gridHeight), documentSize: CGSize(width: gridWidth, height: layout.maxY))
        }
        emptyLabel.isHidden = !contents.isEmpty
        showMore()
        hoverUnderPointer()
        return frame.size
    }

    /// Highlights the tile at `index`, or none. `scrollsIntoView` is for a move by key: the tile is brought into
    /// the part of a long list that shows.
    func select(_ index: Int?, scrollsIntoView: Bool) {
        let before = selected
        selected = index.flatMap { grid.frames.indices.contains($0) ? $0 : nil }
        for (index, element) in tileElements.enumerated() { element.setAccessibilitySelected(index == selected) }
        if selected != before { NSAccessibility.post(element: document, notification: .selectedChildrenChanged) }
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

    /// The tiles as they show now, measured from this view's top left corner.
    var map: PointerMap {
        PointerMap(
            isOpen: true, panel: CGRect(origin: .zero, size: frame.size), viewport: viewport, scrollOffset: scrollOffset, tiles: placed)
    }

    /// The tiles that show now, in whole or in part, as places in the list last shown.
    var tilesInView: [Int] {
        let visible = scrollView.documentVisibleRect
        return grid.frames.indices.filter { grid.frames[$0].intersects(visible) }
    }

    /// Lets go of every tile's images, the largest thing a hidden panel would hold on to.
    func clear() {
        withoutAnimation { tiles.forEach { $0.clear() } }
        toolTipSet.clear()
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

    /// The list goes where the selection is again, wherever the user had scrolled it to.
    func followSelection() { isScrolledByUser = false }

    /// The panel opens on the first tiles, wherever the last opening was left. Nothing says that there are tiles above.
    func scrollToTop() {
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    @objc private func userScrolled() { isScrolledByUser = true }

    @objc private func scrolled() {
        showMore()
        hoverUnderPointer()
        onScroll()
    }

    /// "+N more", in the margin under the tiles, for the ones that only show once the list is scrolled down.
    private func showMore() {
        let bottom = scrollView.documentVisibleRect.maxY
        let count = grid.frames.filter { $0.midY > bottom }.count
        moreLabel.isHidden = count == 0
        guard count > 0 else { return }
        moreLabel.stringValue = "+\(count) more"
        moreLabel.sizeToFit()
        let size = moreLabel.frame.size
        moreLabel.setFrameOrigin(CGPoint(
            x: (bounds.width - size.width) / 2, y: ((SwitcherMetrics.panelPadding - size.height) / 2).rounded()))
    }

    /// How many tiles the "+N more" under them stands for.
    var moreText: String? { moreLabel.isHidden ? nil : moreLabel.stringValue }

    /// Tiles move under a pointer that is still when the list is laid out again or scrolled, and when the panel moves.
    func hoverUnderPointer() {
        guard hoverPolicy.isAwake, let window else { return }
        let point = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let place = map.place(of: CGPoint(x: point.x, y: bounds.height - point.y))
        hover(placed.firstIndex { $0.windowID == place.windowID }, button: place.command)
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

/// VoiceOver. A tile is layers, so the view its layers are in speaks for it.
extension TileGridView {
    /// How VoiceOver reads the Dock's badge: its number when it is one.
    private static func spoken(badge: String) -> String {
        Int(badge).map { "Red badge with number \($0.formatted())" } ?? "Red badge"
    }

    /// One accessibility element per tile, read as its window's title, with the app's name as help.
    func describeTiles(_ contents: [TileContent]) {
        while tileElements.count < contents.count { tileElements.append(TileAccessibilityElement(in: document)) }
        for (index, content) in contents.enumerated() {
            let element = tileElements[index]
            element.frameInParent = grid.frames[index]
            element.setAccessibilityLabel(content.title.isEmpty ? content.appName : content.title)
            element.setAccessibilityHelp([content.appName, content.badge.map(Self.spoken)].compactMap { $0 }.joined(separator: ", "))
        }
        document.setAccessibilityChildren(Array(tileElements.prefix(contents.count)))
    }
}

/// What VoiceOver is given for one tile. Its place on screen is worked out when asked for, so it holds through
/// scrolling and through the panel moving.
final class TileAccessibilityElement: NSAccessibilityElement {
    /// In the coordinates of the view the tiles are drawn in.
    var frameInParent = CGRect.zero
    private weak var parent: NSView?

    init(in parent: NSView) {
        self.parent = parent
        super.init()
        setAccessibilityRole(.button)
        setAccessibilityParent(parent)
    }

    override func accessibilityFrame() -> NSRect {
        let (parent, frame) = (parent, frameInParent)
        // Accessibility asks on the main thread.
        return MainActor.assumeIsolated {
            guard let parent, let window = parent.window else { return .zero }
            return window.convertToScreen(parent.convert(frame, to: nil))
        }
    }
}
