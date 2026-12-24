@testable import Switcher
import Testing

@Suite struct SwitcherSessionTests {
    @Test func theTimeToThePanelCountsFromTheKey() {
        var session = SwitcherSession(start: 100)
        session.shown(at: 100.25, windows: 5, missingPictures: 2)
        #expect(session.secondsUntilShown == 0.25 && session.windows == 5 && session.missingPictures == 2)
        #expect(session.ending == .closed)
    }
}
