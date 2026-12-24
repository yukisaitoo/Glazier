#if DEBUG
import AppKit
import DesktopModel

/// The switcher on made-up windows, for looking at the real panel with no real window behind it: drawn offscreen
/// for the gallery, or shown for real in the preview.
@MainActor
public enum SwitcherSample {
    /// What the tiles show under their titles.
    public enum Pictures: Equatable, Sendable {
        /// App icons: the app runs without Screen Recording.
        case none
        /// App icons in boxes of the windows' shapes: pictures will come and none has landed.
        case awaited
        /// A made-up picture of each window.
        case captured
    }

    private struct App {
        let name: String
        let path: String
        let titles: [String]
    }

    private static let apps = [
        App(name: "Finder", path: "/System/Library/CoreServices/Finder.app", titles: ["Documents", "Downloads"]),
        App(
            name: "Mail", path: "/System/Applications/Mail.app",
            titles: ["Inbox (3 messages)", "Re: The lease for next year and what the landlord said"]),
        App(name: "Notes", path: "/System/Applications/Notes.app", titles: ["Shopping"]),
        App(name: "Preview", path: "/System/Applications/Preview.app", titles: ["Floor plan.pdf", "Receipt 2026-12.pdf"]),
        App(name: "Calendar", path: "/System/Applications/Calendar.app", titles: ["Calendar"]),
        App(name: "Terminal", path: "/System/Applications/Utilities/Terminal.app", titles: ["glazier: zsh", "notes: vim"]),
        App(name: "TextEdit", path: "/System/Applications/TextEdit.app", titles: ["Untitled", "Letter to the council.rtf"])
    ]

    /// `count` windows of a few of Apple's apps, in the switcher's order. Every fourth is minimised. The process
    /// IDs are made up unless `processIDs` gives real ones to hand out in turn.
    public static func windows(_ count: Int, processIDs: [pid_t] = []) -> [DesktopWindow] {
        let all = apps.flatMap { app in app.titles.map { (app.name, $0) } }
        let windows = (0..<count).map { index in
            let (app, title) = all[index % all.count]
            let processID = processIDs.isEmpty ? pid_t(90_000 + index % all.count) : processIDs[index % processIDs.count]
            var window = DesktopWindow(
                id: CGWindowID(9_000 + index), processID: processID, bundleIdentifier: nil, appName: app,
                title: index < all.count ? title : "\(title) \(index / all.count + 1)",
                frame: CGRect(origin: CGPoint(x: 80, y: 60), size: sizes[index % sizes.count]), spaceIDs: [1],
                isMinimized: index % 4 == 3, isFullscreen: false, isOfHiddenApp: false, isInactiveTab: false,
                focusRank: (index + count - 1) % count, creationOrder: index)
            window.dockBadge = badges[app]
            return window
        }
        return SwitcherListResolver.list(of: windows, exceptions: [])
    }

    /// The unread counts of the made-up apps that have one.
    private static let badges = ["Mail": "3", "Calendar": "12"]

    /// Window sizes of several shapes: wide, tall, small.
    private static let sizes = [
        CGSize(width: 1280, height: 800), CGSize(width: 720, height: 900), CGSize(width: 1100, height: 760),
        CGSize(width: 480, height: 320), CGSize(width: 1440, height: 900)
    ]

    /// A made-up picture of a window of this size: a title bar, a sidebar and a few lines.
    static func picture(of size: CGSize, tint: CGFloat) -> DesktopPicture? {
        image(of: size, tint: tint).map { DesktopPicture(image: $0, size: size) }
    }

    private static func image(of size: CGSize, tint: CGFloat) -> CGImage? {
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo) else { return nil }
        // A bitmap context's y grows upward.
        let fill = { (gray: CGFloat, rect: CGRect) in
            context.setFillColor(CGColor(gray: gray, alpha: 1))
            context.fill(rect)
        }
        fill(0.97, CGRect(origin: .zero, size: size))
        fill(0.88, CGRect(x: 0, y: size.height - 52, width: size.width, height: 52))
        context.setFillColor(CGColor(srgbRed: 0.25 + tint * 0.5, green: 0.55, blue: 0.9 - tint * 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: size.width * 0.22, height: size.height - 52))
        for line in 0..<6 {
            let width = size.width * (0.6 - CGFloat(line) * 0.05)
            fill(0.78, CGRect(x: size.width * 0.27, y: size.height - 110 - CGFloat(line) * 44, width: width, height: 16))
        }
        return context.makeImage()
    }

    /// The same with a sheet that hangs past the window's bottom edge, which makes the picture taller than the window.
    private static func pictureWithSheet(of size: CGSize) -> DesktopPicture? {
        let below = (size.height * 0.4).rounded()
        guard let window = image(of: size, tint: 0), let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height + below), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        context.draw(window, in: CGRect(x: 0, y: below, width: size.width, height: size.height))
        context.setFillColor(CGColor(gray: 0.7, alpha: 1))
        // As wide as it is high, so that a stretched one is seen at once.
        context.fill(CGRect(x: (size.width - size.height) / 2, y: 0, width: size.height, height: size.height))
        return context.makeImage().map { DesktopPicture(image: $0, size: CGSize(width: size.width, height: size.height + below)) }
    }

    /// The panel's content for `count` made-up windows, laid out for a display of `displaySize`, with the tile at
    /// `selected` highlighted. For drawing offscreen: it is in no window.
    public static func view(
        windows count: Int, selected: Int?, size: SwitcherMetrics.Size, displaySize: CGSize, isDark: Bool,
        pictures: Pictures = .none
    ) -> NSView {
        let metrics = SwitcherMetrics(
            size: size, displaySize: displaySize, physicalWidth: nil,
            titleHeight: NativeLook.titleHeight(of: TileLook.font(ofSize: size.fontSize)))
        let icons = Dictionary(uniqueKeysWithValues: apps.map { ($0.name, icon(at: $0.path)) })
        let contents = windows(count).map { window in
            let capture = pictures == .captured ? picture(of: window) : nil
            let picture = SwitcherPresenter.picture(capture, windowSize: window.frame?.size, awaitsPictures: pictures != .none)
            var content = TileContent(window, icon: icons[window.appName ?? ""] ?? nil, picture: picture, capture: capture)
            content.badge = window.dockBadge
            return content
        }
        let view = TileGridView()
        view.show(contents, TileStyle(metrics: metrics, isDark: isDark, scale: 2))
        view.select(selected, scrollsIntoView: true)
        return view
    }

    /// A switcher that lists `count` made-up windows and brings none forward. It has no hotkey and no tap: open it
    /// with `triggerPressed`. Its keys work as the real one's do, since they come to its panel. The tiles show the
    /// icons of apps that are running now.
    public static func switcher(windows count: Int, settings: SwitcherSettings, pictures: Pictures = .none) -> WindowSwitcher? {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map(\.processIdentifier)
        let made = windows(count, processIDs: running)
        var desktop = SwitcherDesktop(windows: { made })
        desktop.capturesPictures = { pictures != .none }
        desktop.displayWithActiveMenuBar = { Desktop.displayWithActiveMenuBar }
        if pictures == .captured { desktop.picture = { id in made.first { $0.id == id }.flatMap(picture) } }
        return WindowSwitcher(taps: nil, settings: settings, desktop: desktop)
    }

    /// The content of a Dock preview for `count` made-up windows of one app, laid out for a room of `room`. For
    /// drawing offscreen: it is in no window. `withSheet`: a sheet hangs past the first window.
    public static func dockPreviewView(windows count: Int, withSheet: Bool = false, room: CGSize, isDark: Bool) -> NSView {
        let icon = icon(at: apps[1].path)
        let contents = windows(count).map {
            TileContent($0, icon: icon, picture: .icon, capture: dockPicture(of: $0, withSheet: withSheet))
        }
        let view = AppWindowsView()
        _ = view.show(
            contents, windowSizes: windows(count).map { $0.frame?.size },
            look: .dockPreview(isDark: isDark, scale: 2),
            room: room)
        return view
    }

    /// A Dock preview of `count` made-up windows in the middle of the main screen, with the icons of an app that
    /// is running. Picking a window brings none forward and closes the preview. Call the closure it returns to
    /// take the preview away.
    public static func showDockPreview(windows count: Int, withSheet: Bool = false) -> () -> Void {
        let running = NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular }?.processIdentifier ?? 0
        let made = windows(count, processIDs: [running])
        var desktop = SwitcherDesktop(windows: { made })
        desktop.picture = { id in made.first { $0.id == id }.flatMap { dockPicture(of: $0, withSheet: withSheet) } }
        desktop.visibleSpaces = { [1] }
        let presenter = AppWindowsPresenter(settings: SwitcherSettings(isEnabled: true), desktop: desktop)
        presenter.show(running, anchor: .centered(screen: NSScreen.main?.visibleFrame ?? .zero))
        return { presenter.hide() }
    }

    private static func picture(of window: DesktopWindow) -> DesktopPicture? {
        window.frame.flatMap { picture(of: $0.size, tint: CGFloat(window.id % 5) / 4) }
    }

    private static func dockPicture(of window: DesktopWindow, withSheet: Bool) -> DesktopPicture? {
        withSheet && window.id == 9_000 ? window.frame.flatMap { pictureWithSheet(of: $0.size) } : picture(of: window)
    }

    private static func icon(at path: String) -> CGImage? {
        let image = NSWorkspace.shared.icon(forFile: path)
        var proposed = CGRect(x: 0, y: 0, width: 256, height: 256)
        return image.cgImage(forProposedRect: &proposed, context: nil, hints: nil)
    }
}
#endif
