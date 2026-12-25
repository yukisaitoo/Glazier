import Foundation
@testable import Switcher
import Testing

@MainActor
@Suite struct AppQuitterTests {
    /// What the quitter announced and sent, in order. The process ID is one no running app has.
    private func requests(processID: pid_t = 999_999, isForced: Bool) -> [String] {
        var requests: [String] = []
        let quitter = AppQuitter { processID, kills in
            requests.append("\(kills ? "kill" : "quit") \(processID)")
            return true
        }
        quitter.press(processID: processID, isForced: isForced) { requests.append("announced") }
        return requests
    }

    @Test func aPressAsksTheAppToQuitAndSaysSoBeforehand() {
        #expect(requests(isForced: false) == ["announced", "quit 999999"])
    }

    @Test func aForcedPressKillsAndSaysSoBeforehand() {
        #expect(requests(isForced: true) == ["announced", "kill 999999"])
    }

    @Test func thisAppIsAskedToQuitTheOrdinaryWayAndNeverKilled() {
        let own = ProcessInfo.processInfo.processIdentifier
        #expect(requests(processID: own, isForced: false) == ["quit \(own)"])
        #expect(requests(processID: own, isForced: true) == ["quit \(own)"])
    }
}
