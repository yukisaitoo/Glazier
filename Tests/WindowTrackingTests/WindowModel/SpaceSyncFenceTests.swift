import Testing
@testable import WindowTracking

struct SpaceSyncFenceTests {
    @Test func aWindowThatChangedSpaceDuringTheSyncIsLeftOut() {
        var fence = SpaceSyncFence()
        fence.windowChangedSpace(1)
        let sync = fence.issue()
        fence.windowChangedSpace(2)
        #expect(fence.overtaken(sync) == [2])
    }

    @Test func aNewerSyncReplacesTheWholeAnswer() {
        var fence = SpaceSyncFence()
        let old = fence.issue()
        fence.windowChangedSpace(1)
        let new = fence.issue()
        #expect(fence.overtaken(old) == nil)
        #expect(fence.overtaken(new) == [])
    }
}
