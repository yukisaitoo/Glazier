import Testing
@testable import WindowTracking

struct WsNotificationTests {
    /// The numbers macOS sends: docs/research/window-tracking-facts.md "The window server names a change by number". A
    /// wrong one is noticed nowhere else but in the running app, where its events stay away.
    @Test func eachChangeHasTheNumberTheWindowServerSends() {
        let numbers: [UInt32: WsNotification] = [
            804: .windowDestroyed, 806: .windowMoved, 807: .windowResized, 808: .windowFocused, 811: .windowCreated,
            815: .windowOrderedIn, 816: .windowOrderedOut, 1325: .windowAddedToSpace, 1326: .windowRemovedFromSpace,
            1329: .spaceCurrentChanged, 1401: .activeSpaceChanged
        ]
        for number in UInt32(0)...2000 { #expect(WsNotification(rawValue: number) == numbers[number]) }
    }
}
