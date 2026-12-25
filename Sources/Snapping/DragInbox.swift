import Synchronization

/// Carries samples from the tap thread to the main thread. Only the newest drag event matters, so a drag sample
/// that is still waiting is replaced by the next.
final class DragInbox: Sendable {
    private struct Waiting {
        var samples: [DragSample] = []
        var isDrainAsked = false
    }

    private let waiting = Mutex(Waiting())

    /// True when nobody has yet been asked to drain: the caller then has to ask.
    func add(_ sample: DragSample) -> Bool {
        waiting.withLock { waiting in
            if sample.kind == .dragged, waiting.samples.last?.kind == .dragged { waiting.samples.removeLast() }
            waiting.samples.append(sample)
            defer { waiting.isDrainAsked = true }
            return !waiting.isDrainAsked
        }
    }

    func drain() -> [DragSample] {
        waiting.withLock { waiting in
            defer { waiting = Waiting() }
            return waiting.samples
        }
    }
}
