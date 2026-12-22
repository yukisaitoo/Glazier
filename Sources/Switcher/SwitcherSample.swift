#if DEBUG
import AppKit
import DesktopModel

/// The switcher on made-up windows, for looking at the real panel with no real window behind it: drawn offscreen
/// for the gallery, or shown for real in the preview.
@MainActor
public enum SwitcherSample {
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
            return DesktopWindow(
                id: CGWindowID(9_000 + index), processID: processID, bundleIdentifier: nil, appName: app,
                title: index < all.count ? title : "\(title) \(index / all.count + 1)", frame: nil, spaceIDs: [1],
                isMinimized: index % 4 == 3, isFullscreen: false, isOfHiddenApp: false, isInactiveTab: false,
                focusRank: (index + count - 1) % count, creationOrder: index)
        }
        return SwitcherListResolver.list(of: windows, exceptions: [])
    }

    /// The panel's content for `count` made-up windows, laid out for a display of `displaySize`, with the tile at
    /// `selected` highlighted. For drawing offscreen: it is in no window.
    public static func view(
        windows count: Int, selected: Int?, size: SwitcherMetrics.Size, displaySize: CGSize, isDark: Bool
    ) -> NSView {
        let font = NSFont.systemFont(ofSize: size.fontSize, weight: .medium)
        let metrics = SwitcherMetrics(
            size: size, displaySize: displaySize, physicalWidth: nil,
            titleHeight: NSLayoutManager().defaultLineHeight(for: font).rounded(.up))
        let icons = Dictionary(uniqueKeysWithValues: apps.map { ($0.name, icon(at: $0.path)) })
        let contents = windows(count).map { window in
            TileContent(
                windowID: window.id, title: window.title, icon: icons[window.appName ?? ""] ?? nil, picture: .icon,
                isDimmed: window.isMinimized)
        }
        let view = TileGridView()
        view.show(contents, TileStyle(metrics: metrics, isDark: isDark, scale: 2))
        view.select(selected, scrollsIntoView: true)
        return view
    }

    /// A switcher that lists `count` made-up windows and brings none forward. It has no hotkey and no tap: open it
    /// with `triggerPressed`. Its keys work as the real one's do, since they come to its panel. The tiles show the
    /// icons of apps that are running now.
    public static func switcher(windows count: Int, settings: SwitcherSettings) -> WindowSwitcher? {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map(\.processIdentifier)
        let made = windows(count, processIDs: running)
        return WindowSwitcher(taps: nil, settings: settings, desktop: SwitcherDesktop(windows: { made }))
    }

    private static func icon(at path: String) -> CGImage? {
        let image = NSWorkspace.shared.icon(forFile: path)
        var proposed = CGRect(x: 0, y: 0, width: 256, height: 256)
        return image.cgImage(forProposedRect: &proposed, context: nil, hints: nil)
    }
}
#endif
