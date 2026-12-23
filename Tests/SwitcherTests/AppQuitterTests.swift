import Foundation
@testable import Switcher
import Testing

@MainActor
@Suite struct AppQuitterTests {
    /// What the quitter announced and sent, in order.
    private final class Sent {
        var requests: [String] = []
    }

    /// A process ID no running app has, so the look at launchd's files finds nothing that restarts it.
    private let processID: pid_t = 999_999

    private func quitter(_ sent: Sent) -> AppQuitter {
        AppQuitter { processID, kills in
            sent.requests.append("\(kills ? "kill" : "quit") \(processID)")
            return true
        }
    }

    /// The look at launchd's files is made off the main thread, and its answer comes back on a later turn of the
    /// main actor, which other tests share and can hold for longer than any fixed wait. So a test that expects
    /// a request waits for it, up to ten seconds, and only one that expects none waits a fixed second.
    private func settle(_ sent: Sent? = nil, until count: Int = 0) async throws {
        guard let sent else { return try await Task.sleep(for: .seconds(1)) }
        for _ in 0..<200 where sent.requests.count < count { try await Task.sleep(for: .milliseconds(50)) }
    }

    @Test func theFirstPressAsksTheAppToQuitAndSaysSoBeforehand() async throws {
        let sent = Sent()
        quitter(sent).press(
            processID: processID, isForced: false, isStillSelected: { true }, willAct: { sent.requests.append("announced") })
        try await settle(sent, until: 2)
        #expect(sent.requests == ["announced", "quit 999999"])
    }

    @Test func nothingIsSentWhenTheSelectionHasMovedOn() async throws {
        let sent = Sent()
        quitter(sent).press(processID: processID, isForced: false, isStillSelected: { false }, willAct: {})
        try await settle()
        #expect(sent.requests.isEmpty)
    }

    @Test func pressingAgainAsksAgainAndDoesNotKill() async throws {
        let sent = Sent()
        let quitter = quitter(sent)
        for count in 1...3 {
            quitter.press(processID: processID, isForced: false, isStillSelected: { true }, willAct: {})
            try await settle(sent, until: count)
        }
        #expect(sent.requests == ["quit 999999", "quit 999999", "quit 999999"])
    }

    @Test func aForcedPressKillsAtOnceAndSaysSoBeforehand() async throws {
        let sent = Sent()
        quitter(sent).press(
            processID: processID, isForced: true, isStillSelected: { true }, willAct: { sent.requests.append("announced") })
        try await settle(sent, until: 2)
        #expect(sent.requests == ["announced", "kill 999999"])
    }

    @Test func thisAppIsAskedToQuitTheOrdinaryWayAndNeverKilled() async throws {
        let sent = Sent()
        let own = ProcessInfo.processInfo.processIdentifier
        quitter(sent).press(processID: own, isForced: false, isStillSelected: { true }, willAct: {})
        quitter(sent).press(processID: own, isForced: true, isStillSelected: { true }, willAct: {})
        #expect(sent.requests == ["quit \(own)", "quit \(own)"])
    }
}
