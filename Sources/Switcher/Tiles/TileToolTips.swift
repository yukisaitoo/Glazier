import AppKit
import DesktopModel

/// The tooltips of tiles, which are layers and have none of their own: they belong to the view the layers are in.
@MainActor
final class TileToolTips {
    /// A rectangle of the view and the words shown when the pointer rests in it.
    struct ToolTip: Equatable {
        let rect: CGRect
        let text: NSString
    }

    private(set) var all: [ToolTip] = []
    private let view: NSView

    init(in view: NSView) {
        self.view = view
    }

    /// A title that is cut short gets a tooltip with the whole of it, and each window button one that names it.
    /// AppKit keeps a tracking area for each, so they are only set again when one has changed. `origins` are the
    /// tiles' in the view.
    func show(_ contents: [TileContent], _ layouts: [TileLayout], at origins: [CGPoint], _ look: TileLook) {
        var tips: [ToolTip] = []
        for ((content, layout), origin) in zip(zip(contents, layouts), origins) {
            let place = { (rect: CGRect) in rect.offsetBy(dx: origin.x, dy: origin.y) }
            if (content.title as NSString).size(withAttributes: [.font: look.font]).width > layout.title.width {
                tips.append(ToolTip(rect: place(layout.title), text: content.title as NSString))
            }
            tips += zip(content.buttons, layout.buttons).map { ToolTip(rect: place($1), text: Self.name(of: $0, on: content)) }
        }
        guard tips != all else { return }
        all = tips
        view.removeAllToolTips()
        // A tooltip's owner is asked for its description, and is not kept alive by the view: `all` keeps it.
        // See docs/research/panels.md "A view can give tooltips and VoiceOver elements for things it draws as layers".
        for tip in tips { view.addToolTip(tip.rect, owner: tip.text, userData: nil) }
    }

    func clear() {
        view.removeAllToolTips()
        all = []
    }

    private static func name(of command: DesktopWindow.Command, on content: TileContent) -> NSString {
        switch command {
        case .close: "Close Window"
        case .toggleMinimized: content.isMinimized ? "Restore Window" : "Minimize Window"
        case .toggleFullScreen: content.isFullscreen ? "Exit Full Screen" : "Enter Full Screen"
        }
    }
}
