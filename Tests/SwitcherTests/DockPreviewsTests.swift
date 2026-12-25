import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

/// Dock previews with no window switcher anywhere: they are a feature of their own.
@MainActor
@Suite struct DockPreviewsTests {
    /// What the previews asked of a made-up desktop.
    private final class Asked {
        var isHoverWatched = false
        var isObserved = false
        var demand = PictureDemand()

        @MainActor var desktop: SwitcherDesktop {
            var desktop = SwitcherDesktop(windows: { [] })
            desktop.watchDockHover = { self.isHoverWatched = $0 }
            desktop.observe = { _ in
                self.isObserved = true
                return { self.isObserved = false }
            }
            desktop.setPictureMaxPixelSize = { self.demand.setMaxPixelSize($1, for: $0) }
            return desktop
        }
    }

    private func settings(switcher: Bool, previews: Bool) -> SwitcherSettings {
        var settings = SwitcherSettings(isEnabled: switcher)
        settings.showsDockPreviews = previews
        return settings
    }

    @Test func theyRunWithTheSwitcherOff() {
        let asked = Asked()
        let previews = DockPreviews(settings: settings(switcher: false, previews: true), desktop: asked.desktop)
        #expect(asked.isHoverWatched && asked.isObserved)
        #expect(asked.demand.maxPixelSize.height >= DockPreviewLayout(size: .medium).thumbnailBox.height)
        previews.stop()
    }

    /// Captured for the old size, a picture would be blurred when it is drawn larger.
    @Test func aLargerSizeChosenWhileTheyRunAsksForLargerPictures() {
        let asked = Asked()
        var settings = settings(switcher: false, previews: true)
        let previews = DockPreviews(settings: settings, desktop: asked.desktop)
        let before = asked.demand.maxPixelSize
        settings.dockPreviewSize = .large
        previews.update(settings)
        #expect(asked.demand.maxPixelSize.height > before.height)
        previews.stop()
    }

    @Test func theirOwnSwitchStartsAndStopsThem() {
        let asked = Asked()
        let previews = DockPreviews(settings: settings(switcher: true, previews: false), desktop: asked.desktop)
        #expect(!asked.isHoverWatched && !asked.isObserved)
        previews.update(settings(switcher: true, previews: true))
        #expect(asked.isHoverWatched && asked.isObserved)
        previews.update(settings(switcher: true, previews: false))
        #expect(!asked.isHoverWatched && !asked.isObserved)
        #expect(asked.demand.maxPixelSize == .zero)
    }
}
