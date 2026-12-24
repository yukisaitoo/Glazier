import DesktopModel
@testable import Switcher
import Testing

@Suite struct SwitcherRefreshPolicyTests {
    @Test func aFocusChangeIsNotKeptWaiting() {
        #expect(SwitcherRefreshPolicy.timing(after: .focus) == .nextTurn)
    }

    @Test(arguments: [DesktopChange.windows, .picture(1), .noPicture(1), .dockHover])
    func otherChangesAreGathered(_ change: DesktopChange) {
        #expect(SwitcherRefreshPolicy.timing(after: change) != .nextTurn)
    }
}
