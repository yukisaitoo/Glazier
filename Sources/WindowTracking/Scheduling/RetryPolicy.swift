import Foundation

/// Backoff + give-up policy for retrying an AX call, and what an attempt's outcome does to its app.
enum RetryPolicy {
    static let backoffStepsNs: [UInt64] = [200 * NSEC_PER_MSEC, NSEC_PER_SEC, 2 * NSEC_PER_SEC, 5 * NSEC_PER_SEC]
    static let giveUpAfterNs: UInt64 = 60 * NSEC_PER_SEC

    enum Step: Equatable {
        /// done with this call; the key's pending request, if any, starts now
        case complete
        case retry(delayNs: UInt64)
        /// the budget ran out with no answer
        case giveUp
    }

    /// retry N uses step N, clamped to the last (so it stays at 5s); negative counts floor to the first step.
    static func backoffDelayNs(retryCount: Int) -> UInt64 {
        backoffStepsNs[min(max(0, retryCount), backoffStepsNs.count - 1)]
    }

    /// What follows one attempt: `failure` is what it threw, nil when it succeeded. `elapsedNs` runs from the
    /// call's first attempt.
    static func step(after failure: Error?, elapsedNs: UInt64, retryCount: Int, hasPending: Bool) -> Step {
        guard let failure else { return .complete }
        switch failure {
        case AxError.noAnswer, AxError.appUnresponsiveDoNotRetry: return .complete
        default: break
        }
        // A newer request for the key replaces the call that failed and starts now, not after the backoff.
        if hasPending { return .complete }
        if elapsedNs >= giveUpAfterNs { return .giveUp }
        return .retry(delayNs: backoffDelayNs(retryCount: retryCount))
    }

    /// Whether `failure` moves its app's calls to the quarantine lane until one of them succeeds.
    static func marksUnresponsive(_ failure: Error) -> Bool {
        switch failure {
        case AxError.appUnresponsive, AxError.appUnresponsiveDoNotRetry: true
        default: false
        }
    }
}
