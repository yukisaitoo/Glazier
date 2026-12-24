import Testing
@testable import WindowTracking

struct OwedCapturesTests {
    @Test func aRequestForAnOpenSwitcherTakesOverTheOneItReplaced() {
        var owed = OwedCaptures()
        owed.note(1, .refreshUiAfterExternalEvent)
        owed.note(1, .refreshOnlyThumbnailsAfterShowUi)
        #expect(owed.take(1, .refreshOnlyThumbnailsAfterShowUi) == .refreshUiAfterExternalEvent)
        #expect(owed.take(1, .refreshOnlyThumbnailsAfterShowUi) == .refreshOnlyThumbnailsAfterShowUi)
    }

    @Test func aRequestForAnOpenSwitcherAloneIsOwedNothing() {
        var owed = OwedCaptures()
        owed.note(1, .refreshOnlyThumbnailsAfterShowUi)
        owed.note(2, .refreshUiAfterExternalEvent)
        #expect(owed.take(1, .refreshOnlyThumbnailsAfterShowUi) == .refreshOnlyThumbnailsAfterShowUi)
    }

    @Test func aWindowThatWentIsForgotten() {
        var owed = OwedCaptures()
        owed.note(1, .refreshUiAfterExternalEvent)
        owed.forget(1)
        #expect(owed.take(1, .refreshOnlyThumbnailsAfterShowUi) == .refreshOnlyThumbnailsAfterShowUi)
    }
}
