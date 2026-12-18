import AppKit
import Foundation
import Settings
import SettingsUI
import SpaceSwitching
import SwiftUI
import Testing
import TestSupport

/// Writes the offscreen renders of each settings page as PNGs for visual review. The sidebar and the window
/// frame are AppKit's and only show in a capture of the real window: `scripts/probe-settings-window.sh`. Run it through
/// `scripts/render.sh <dir>`. Without GLAZIER_RENDER_DIR it does nothing.
@MainActor
@Suite struct SettingsRenderGallery {
    private func model(showing page: SettingsPage) -> SettingsModel {
        let model = SettingsModel()
        model.page = page
        model.loginItem = .needsApproval
        model.showsMenuBarItem = false
        model.accessibility = .granted
        model.screenRecording = .skipped
        model.version = "Version 0.1.0 (abc1234)"
        model.spaces = SpaceSettings(isEnabled: true, isSmooth: false, overridesSwipe: true, detectsOverlays: true)
        // Key codes 123 and 124 are the left and right arrow keys.
        let left = Shortcut(keyCode: 123, modifiers: [.control, .command])
        let titles = ["left": "Move left a Space", "right": "Move right a Space"]
        // Both actions hold the left arrow shortcut, so each row names the other, as the app would show a clash.
        let rows = [("left", "right"), ("right", "left")].map { id, other in
            let advice = ShortcutAdvice.text(problems: [.sharedWith([other])], failure: nil, titles: titles)
            return SettingsModel.ShortcutRow(id: id, title: titles[id] ?? id, shortcut: left, advice: advice)
        }
        model.shortcutRows = rows + [.init(id: "settings", title: "Open Settings", shortcut: nil)]
        return model
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeSettingsRenders() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for page in SettingsPage.allCases {
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let view = SettingsPageView(model: model(showing: page))
                let bitmap = try #require(OffscreenRenderer.render(view, size: CGSize(width: 500, height: 390), appearance: appearance))
                try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("settings-\(page.rawValue)-\(suffix).png"))
            }
        }
    }
}
