import CoreGraphics
import Testing
@testable import WindowTracking

/// The front app the driver takes from the world when no activation has told it of one, and the answer of a process
/// that is gone. `AttentionDriverSpecs.md`, "Seeding the front process".
struct AttentionDriverSeedingTests {
    private let pid: pid_t = 10

    private func context(frontmost: pid_t?, generation: UInt64 = 1) -> AttentionDriver.Context {
        AttentionDriver.Context(
            generation: { ProcessGeneration(pid: $0, generation: generation) }, representativeOf: { $0 },
            frontmostPid: { frontmost }, answerPending: { _ in false })
    }

    @Test func anAnswerFromTheAppAlreadyInFrontIsTheFront() {
        var driver = AttentionDriver()
        let answer = ReducerInput.axFocusedWindowRead(pid: pid, wid: 2, viaActivationRead: false)
        #expect(driver.decide(answer, context: context(frontmost: pid)).wid == 2)
        var unseeded = AttentionDriver()
        #expect(unseeded.decide(answer, context: context(frontmost: nil)).wid == nil)
    }

    @Test func aSettledAnswerFromAnAppFoundInFrontMeanwhileIsTheFront() {
        var driver = AttentionDriver()
        let offer = driver.offerSemantic(pid: pid, wid: 2, context: context(frontmost: nil))
        #expect(driver.decideSemantic(offer, context: context(frontmost: pid)).wid == 2)
    }

    @Test func offeringAnAnswerSeedsTheFrontApp() {
        var driver = AttentionDriver()
        _ = driver.offerSemantic(pid: pid, wid: 2, context: context(frontmost: pid))
        #expect(driver.attention.frontProcess?.pid == pid)
    }

    /// The process ID was handed to a new process while the answer settled, and nothing announced the exit.
    @Test func anAnswerOfAnEarlierProcessWithTheSameIDMovesNothing() {
        var driver = AttentionDriver()
        _ = driver.decide(.appActivated(pid: pid, now: 0), context: context(frontmost: nil))
        let offer = driver.offerSemantic(pid: pid, wid: 1, context: context(frontmost: nil))
        #expect(driver.decideSemantic(offer, context: context(frontmost: nil, generation: 2)).wid == nil)
        #expect(driver.decideSemantic(offer, context: context(frontmost: nil)).wid == 1)
    }
}
