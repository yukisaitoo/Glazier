/// Why an AX call produced no answer, which decides what `AxCallScheduler` does next (`RetryPolicy`). See
/// `AXUIElement.throwIfNotSuccess`.
enum AxError: Error {
    /// `.cannotComplete`: the messaging timeout expired on a busy app. Retried with backoff, and marks the app
    /// unresponsive.
    case appUnresponsive
    /// The same timeout in a call that must not be asked again here: its owner has a retry of its own, or the
    /// question has moved on. Marks the app unresponsive all the same.
    case appUnresponsiveDoNotRetry
    /// Nothing could be learned now, which says nothing about the app: the screen is locked, a subscription
    /// failed in a way that may pass, or the app refused a read whose answer is still owed (the liveness
    /// second opinion, `WindowCloseConfirmation.confirmAbsentFromApp`). Retried with backoff; never marks the app
    /// unresponsive.
    case retryLater
    /// any other AX error — a dead element, an unimplemented attribute, an app refusing the API. Permanent
    /// for this call: retrying re-asks a question that cannot be answered, and marking the app unresponsive
    /// for it quarantines a process that is answering fine.
    case noAnswer
}
