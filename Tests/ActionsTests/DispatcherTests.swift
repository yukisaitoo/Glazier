import Actions
import Testing

@MainActor
@Suite struct DispatcherTests {
    @Test func anActionWithNoHandlerDoesNotRun() {
        #expect(Dispatcher().dispatch(.openSettings, from: .menu) == .noHandler)
    }

    @Test func anActionRunsItsHandlerOncePerDispatch() {
        let dispatcher = Dispatcher()
        var runs = 0
        dispatcher.setHandler(for: .openSettings) { runs += 1 }
        #expect(dispatcher.dispatch(.openSettings, from: .hotkey) == .ran)
        #expect(dispatcher.dispatch(.openSettings, from: .controlChannel) == .ran)
        #expect(runs == 2)
    }

    @Test func aLaterHandlerReplacesTheEarlierOne() {
        let dispatcher = Dispatcher()
        var ran: [String] = []
        dispatcher.setHandler(for: .openSettings) { ran.append("first") }
        dispatcher.setHandler(for: .openSettings) { ran.append("second") }
        dispatcher.dispatch(.openSettings, from: .menu)
        #expect(ran == ["second"])
    }

    @Test func aRemovedHandlerNoLongerRuns() {
        let dispatcher = Dispatcher()
        var runs = 0
        dispatcher.setHandler(for: .nextSpace) { runs += 1 }
        dispatcher.removeHandler(for: .nextSpace)
        #expect(dispatcher.dispatch(.nextSpace, from: .hotkey) == .noHandler)
        #expect(runs == 0)
    }

    @Test func aHandlerOnlyRunsForItsOwnAction() {
        let dispatcher = Dispatcher()
        var runs = 0
        dispatcher.setHandler(for: .nextSpace) { runs += 1 }
        dispatcher.dispatch(.openSettings, from: .menu)
        #expect(runs == 0)
    }
}
