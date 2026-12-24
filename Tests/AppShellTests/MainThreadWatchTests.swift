@testable import AppShell
import Foundation
import Testing
import TestSupport

@MainActor
@Suite struct MainThreadWatchTests {
    @Test func aLongTurnIsToldWithHowLongItTook() async throws {
        var turns: [TimeInterval] = []
        let watch = MainThreadWatch { turns.append($0) }
        try await Task.sleep(for: .milliseconds(50))
        DispatchQueue.main.async { Thread.sleep(forTimeInterval: 0.15) }
        // Other tests share the main thread, and a shorter long turn of theirs is told of too.
        try await waitUntil { turns.contains { $0 >= 0.15 } }
        withExtendedLifetime(watch) {}
        #expect(turns.contains { $0 >= 0.15 })
    }
}
