import CoreGraphics
import DesktopModel
import Testing

@Suite struct PictureDemandTests {
    @Test func nothingIsWantedWhileNoFeatureIsOn() {
        #expect(!PictureDemand().isUiOpen)
        #expect(PictureDemand().maxPixelSize == .zero)
    }

    @Test func oneFeatureClosingLeavesTheOthersPanelCounted() {
        var demand = PictureDemand()
        demand.setOpen(true, for: .switcher)
        demand.setOpen(true, for: .dockPreviews)
        demand.setOpen(false, for: .dockPreviews)
        #expect(demand.isUiOpen)
        demand.setOpen(false, for: .switcher)
        #expect(!demand.isUiOpen)
    }

    @Test func theSizeCoversEveryFeatureAndFollowsOneThatGoesOff() {
        var demand = PictureDemand()
        demand.setMaxPixelSize(CGSize(width: 800, height: 300), for: .switcher)
        demand.setMaxPixelSize(CGSize(width: 560, height: 360), for: .dockPreviews)
        #expect(demand.maxPixelSize == CGSize(width: 800, height: 360))
        demand.setMaxPixelSize(.zero, for: .switcher)
        #expect(demand.maxPixelSize == CGSize(width: 560, height: 360))
    }
}
