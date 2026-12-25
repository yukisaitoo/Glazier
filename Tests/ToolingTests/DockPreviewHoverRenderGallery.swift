import AppKit
import DesktopModel
@testable import Switcher
import Testing
import TestSupport

/// A Dock preview with the pointer on the middle of its first tile's picture: a state no `PreviewScenario` can be put into.
@MainActor
@Suite struct DockPreviewHoverRenderGallery {
    @Test(.enabled(if: RenderFolder.isGiven))
    func writeHoverRender() throws {
        try RenderFolder.write("dock-preview-hover") { appearance in
            let view = try #require(SwitcherSample.dockPreviewView(
                windows: 3, size: .medium, room: CGSize(width: 1300, height: 900), isDark: appearance == .darkAqua) as? DockPreviewView)
            let event = try #require(NSEvent.mouseEvent(
                with: .mouseMoved, location: CGPoint(x: 100, y: view.bounds.height - 100), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
            view.mouseMoved(with: event)
            return OffscreenRenderer.render(view, size: view.frame.size, appearance: appearance)
        }
    }
}
