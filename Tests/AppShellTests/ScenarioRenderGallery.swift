import AppKit
@testable import AppShell
import Foundation
import Permissions
@testable import SettingsUI
import SpaceSwitching
import SwiftUI
import Switcher
import Testing
import TestSupport

/// Draws every preview scenario offscreen, light and dark, as `<id>-light.png` and `<id>-dark.png`, and lists
/// them in `scenarios.tsv` for `scripts/gallery.sh`. A menu cannot be drawn offscreen, so a menu scenario is
/// written as `<id>.txt`, one item per line. Run it through `scripts/render.sh <dir>` or `scripts/gallery.sh`.
/// Without GLAZIER_RENDER_DIR it does nothing. With GLAZIER_RENDER_CONTRAST set, the settings pages and onboarding
/// are drawn as SwiftUI draws them with Increase Contrast on: docs/research/offscreen-rendering.md "Increase
/// Contrast draws offscreen only where SwiftUI does the drawing".
@MainActor
@Suite struct ScenarioRenderGallery {
    /// The page's share of the settings window: its width less the sidebar, its height less the title bar's 50 points.
    private static let pageSize = CGSize(
        width: SettingsWindow.size.width - SettingsWindow.sidebarWidth, height: SettingsWindow.size.height - 50)
    private static let appearances = [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)]
    private static let contrast: ColorSchemeContrast =
        ProcessInfo.processInfo.environment["GLAZIER_RENDER_CONTRAST"] == nil ? .standard : .increased

    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeScenarioRenders() throws {
        let environment = ProcessInfo.processInfo.environment
        let folder = URL(fileURLWithPath: try #require(environment["GLAZIER_RENDER_DIR"]))
        // A test process has no bundle and so no icon of its own: About and onboarding would show a folder.
        if let icon = environment["GLAZIER_RENDER_ICON"].flatMap(NSImage.init(contentsOfFile:)) {
            NSApplication.shared.applicationIconImage = icon
        }
        var lines: [String] = []
        for scenario in PreviewScenario.all {
            let kind = try write(scenario, to: folder)
            lines.append([scenario.id, scenario.group, scenario.title, kind, scenario.hint ?? ""].joined(separator: "\t"))
        }
        let list = lines.joined(separator: "\n") + "\n"
        try list.write(to: folder.appendingPathComponent("scenarios.tsv"), atomically: true, encoding: .utf8)
    }

    /// The preview's own window, for checking it without starting the preview. Not part of the gallery page.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writePickerRender() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        let bitmap = try #require(OffscreenRenderer.render(PreviewPickerView { _ in }, size: CGSize(width: 300, height: 620)))
        try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("preview-picker.png"))
    }

    /// Returns what was written: "image", "tall" for an image of a page longer than the window, or "text".
    private func write(_ scenario: PreviewScenario, to folder: URL) throws -> String {
        let state = scenario.state
        switch scenario.surface {
        case .menu:
            let entries = MenuBarItem.entries(offersSetup: state.offersSetup, offersScreenRecording: state.offersScreenRecording)
            let items = entries.map { $0 == .separator ? "---" : $0.title }.joined(separator: "\n") + "\n"
            try items.write(to: folder.appendingPathComponent("\(scenario.id).txt"), atomically: true, encoding: .utf8)
            return "text"
        case .onboarding:
            let view = OnboardingView(
                accessibility: state.accessibility, screenRecording: state.screenRecording, menuBarGlyph: MenuBarGlyph.image,
                showsMenuBarItem: state.showsMenuBarItem)
            try write(view, size: NSHostingView(rootView: view).fittingSize, scenario, to: folder)
            return "image"
        case .spaceNumber(let isBlank):
            try write(scenario, to: folder) { _ in
                // The second Space, as the preview shows it.
                let view = SpaceNumberView()
                view.number = isBlank ? "" : "2"
                return view
            }
            return "image"
        case .dockPreview(let windows, let withSheet):
            // The room above a Dock at the bottom of the owner's display.
            let room = CGSize(width: 1344, height: 900)
            try write(scenario, to: folder) {
                SwitcherSample.dockPreviewView(windows: windows, withSheet: withSheet, room: room, isDark: $0)
            }
            return "image"
        case .switcher(let windows, let pictures):
            try write(scenario, to: folder) { isDark in
                // The owner's display, and the tile a switcher opened from the second window starts on.
                SwitcherSample.view(
                    windows: windows, selected: windows > 1 ? 1 : nil, size: state.switcher.size,
                    displaySize: CGSize(width: 1680, height: 1050), isDark: isDark, pictures: pictures)
            }
            return "image"
        case .settings(let page):
            let model = SettingsModel()
            model.page = page
            state.show(in: model)
            let view = SettingsPageView(model: model)
            // A form scrolls, so it has no height of its own until it is told not to.
            let unrolled = view.scrollDisabled(true).fixedSize(horizontal: false, vertical: true).frame(width: Self.pageSize.width)
            let height = max(Self.pageSize.height, NSHostingView(rootView: unrolled).fittingSize.height)
            try write(view, size: CGSize(width: Self.pageSize.width, height: height), scenario, to: folder)
            return height > Self.pageSize.height ? "tall" : "image"
        }
    }

    /// Draws an AppKit view in both appearances. `makeView` is asked for a new one each time: the renderer moves the view
    /// into a window of its own and resizes it.
    private func write(_ scenario: PreviewScenario, to folder: URL, makeView: (_ isDark: Bool) -> NSView) throws {
        for (suffix, appearance) in Self.appearances {
            let view = makeView(appearance == .darkAqua)
            let bitmap = try #require(OffscreenRenderer.render(view, size: view.frame.size, appearance: appearance))
            try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("\(scenario.id)-\(suffix).png"))
        }
    }

    private func write(_ view: some View, size: CGSize, _ scenario: PreviewScenario, to folder: URL) throws {
        let title = scenario.state.shortcuts.first { $0.id == scenario.recordsShortcutOf }?.title
        let drawn = view.environment(\._colorSchemeContrast, Self.contrast)
        for (suffix, appearance) in Self.appearances {
            let bitmap = try #require(OffscreenRenderer.render(drawn, size: size, appearance: appearance) { hosted in
                if let title { hosted.pressShortcutButton(titled: title) }
            })
            try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("\(scenario.id)-\(suffix).png"))
        }
    }
}
