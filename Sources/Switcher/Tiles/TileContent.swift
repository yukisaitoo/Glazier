import AppKit
import DesktopModel

/// How every tile of one showing is drawn.
struct TileStyle {
    let metrics: SwitcherMetrics
    let isDark: Bool
    /// How many pixels the panel's display has to a point: a text layer draws at one unless told.
    let scale: CGFloat
    /// Whether a window without a picture is to get one. Without Screen Recording none comes.
    var awaitsPictures = true
}

/// How one tile's own layers are drawn, whatever lays the tiles out.
struct TileLook {
    let fontSize: CGFloat
    /// The title's weight: medium in the switcher.
    var isMedium = true
    let isDark: Bool
    let scale: CGFloat

    var font: NSFont { Self.font(ofSize: fontSize, isMedium: isMedium) }

    /// The font a title is drawn in, for measuring one before there is a tile.
    static func font(ofSize size: CGFloat, isMedium: Bool = true) -> NSFont {
        .systemFont(ofSize: size, weight: isMedium ? .medium : .regular)
    }

    static func dockPreview(isDark: Bool, scale: CGFloat) -> TileLook {
        TileLook(fontSize: DockPreviewLayout.fontSize, isMedium: false, isDark: isDark, scale: scale)
    }
}

extension TileStyle {
    var look: TileLook { TileLook(fontSize: metrics.fontSize, isDark: isDark, scale: scale) }
}

/// What one tile shows, as values.
struct TileContent {
    let windowID: CGWindowID
    let title: String
    /// The app's icon, for the title row and for where a picture would be. Nil until it has been loaded.
    let icon: CGImage?
    /// The size of the window, which gives the tile its shape while there is no picture. Nil when it is not known.
    var windowSize: CGSize?
    /// The window's picture, which the tile draws. Nil when there is none, and the app icon is drawn.
    var capture: DesktopPicture?
    /// A minimised window, or a window of a hidden app.
    let isDimmed: Bool
    /// Read out after the title by VoiceOver.
    var appName: String?
    /// The text of the red badge on the app's Dock icon, if it has one.
    var badge: String?
    /// The window buttons the tile shows, in the order a title bar has them.
    var buttons: [DesktopWindow.Command] = []
    /// Whether the yellow button brings the window back.
    var isMinimized = false
    /// Turns the full screen button's symbol around.
    var isFullscreen = false
}

extension TileContent {
    /// The tile that stands for `window`, in the switcher and in a Dock preview alike. The badge is left out: only
    /// the switcher shows one.
    init(_ window: DesktopWindow, icon: CGImage?, capture: DesktopPicture?) {
        self.init(
            windowID: window.id, title: window.title.isEmpty ? window.appName ?? "" : window.title, icon: icon,
            windowSize: window.frame?.size, capture: capture, isDimmed: window.isMinimized || window.isOfHiddenApp, appName: window.appName,
            buttons: DesktopWindow.Command.allCases.filter(window.offeredCommands.contains), isMinimized: window.isMinimized,
            isFullscreen: window.isFullscreen)
    }
}
