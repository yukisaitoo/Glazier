import Foundation
@testable import Switcher
import Testing
import TestSupport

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

    @Test func theFirstPressAsksTheAppToQuitAndSaysSoBeforehand() async throws {
        let sent = Sent()
        quitter(sent).press(
            processID: processID, isForced: false, isStillSelected: { true }, willAct: { sent.requests.append("announced") })
        try await waitUntil { sent.requests.count == 2 }
        #expect(sent.requests == ["announced", "quit 999999"])
    }

    @Test func nothingIsSentWhenTheSelectionHasMovedOn() async throws {
        let sent = Sent()
        quitter(sent).press(processID: processID, isForced: false, isStillSelected: { false }, willAct: {})
        // The look at launchd's files is made off the main thread, and nothing tells of one that led to nothing.
        try await Task.sleep(for: .seconds(1))
        #expect(sent.requests.isEmpty)
    }

    @Test func pressingAgainAsksAgainAndDoesNotKill() async throws {
        let sent = Sent()
        let quitter = quitter(sent)
        for count in 1...3 {
            quitter.press(processID: processID, isForced: false, isStillSelected: { true }, willAct: {})
            try await waitUntil { sent.requests.count == count }
        }
        #expect(sent.requests == ["quit 999999", "quit 999999", "quit 999999"])
    }

    @Test func aForcedPressKillsAtOnceAndSaysSoBeforehand() async throws {
        let sent = Sent()
        quitter(sent).press(
            processID: processID, isForced: true, isStillSelected: { true }, willAct: { sent.requests.append("announced") })
        try await waitUntil { sent.requests.count == 2 }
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
