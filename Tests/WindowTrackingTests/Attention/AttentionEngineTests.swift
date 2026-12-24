import Darwin
import Testing
@testable import WindowTracking

/// Which process a process ID stands for. macOS hands an ID out again, and what a dead process said must not count for
/// the new one. The engine's table is shared, so each test has an ID of its own, far above any that macOS gives.
@MainActor struct AttentionEngineTests {
    @Test func aProcessNamedBeforeItsStartKeepsThatGeneration() {
        let pid: pid_t = 4_000_001
        let named = AttentionEngine.generation(of: pid)
        AttentionEngine.processStarted(pid)
        #expect(AttentionEngine.generation(of: pid) == named, "what waited for its window under that generation is dropped")
    }

    @Test func aReusedProcessIDIsANewProcess() {
        for (pid, isNamedFirst) in [(pid_t(4_000_002), true), (4_000_003, false)] {
            if isNamedFirst { _ = AttentionEngine.generation(of: pid) }
            AttentionEngine.processStarted(pid)
            let first = AttentionEngine.generation(of: pid)
            AttentionEngine.processExited(pid)
            AttentionEngine.processStarted(pid)
            #expect(AttentionEngine.generation(of: pid) == first + 1)
        }
    }
}
