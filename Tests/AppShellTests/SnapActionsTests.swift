import Actions
@testable import AppShell
import Snapping
import Testing

struct SnapActionsTests {
    @Test func eachSnappingActionHasItsLayoutAndNoOtherActionHasOne() {
        #expect(Action.leftHalf.snapLayout == .leftHalf)
        #expect(Action.rightHalf.snapLayout == .rightHalf)
        #expect(Action.topHalf.snapLayout == .topHalf)
        #expect(Action.bottomHalf.snapLayout == .bottomHalf)
        #expect(Action.fillScreen.snapLayout == .fill)
        for action in Action.allCases { #expect((action.snapLayout != nil) == (action.feature == .snapping)) }
    }

    @Test func aLayoutGoesByItsActionsName() {
        #expect(SnapLayout.bottomHalf.actionName == "bottomHalf")
        #expect(SnapLayout.fill.actionName == "fillScreen")
    }
}
