import Foundation

/// Main-thread batching with one outstanding operation. Requests during a read form the next batch, but do not
/// invalidate its answer: apply it before calling `finish`, so continuous input makes progress. Semantic changes can
/// explicitly invalidate individual keys without discarding the rest of a batch.
///
/// `read` must call `finish` exactly once, on main, even for an empty answer, or nothing is scheduled again.
final class BatchCoalescer<Key: Hashable> {
    private var pending = Set<Key>()
    private var current = Set<Key>()
    private var scheduledOrRunning = false
    private let enqueue: (@escaping () -> Void) -> Void
    private let read: (Set<Key>, @escaping () -> Void) -> Void

    init(enqueue: @escaping (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) },
         read: @escaping (Set<Key>, @escaping () -> Void) -> Void) {
        self.enqueue = enqueue
        self.read = read
    }

    func request(_ keys: Set<Key>) {
        dispatchPrecondition(condition: .onQueue(.main))
        pending.formUnion(keys)
        scheduleIfNeeded()
    }

    /// Returns the keys whose running read is dropped by this.
    @discardableResult
    func invalidate(_ keys: Set<Key>) -> Set<Key> {
        dispatchPrecondition(condition: .onQueue(.main))
        let dropped = current.intersection(keys)
        current.subtract(dropped)
        return dropped
    }

    /// Read before `finish`: a key is eligible only until a newer semantic event invalidates it.
    func accepts(_ key: Key) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        return current.contains(key)
    }

    private func scheduleIfNeeded() {
        guard !scheduledOrRunning, !pending.isEmpty else { return }
        scheduledOrRunning = true
        enqueue { [self] in
            let batch = pending
            pending.removeAll(keepingCapacity: true)
            current = batch
            read(batch) { [self] in
                dispatchPrecondition(condition: .onQueue(.main))
                current.removeAll(keepingCapacity: true)
                scheduledOrRunning = false
                scheduleIfNeeded()
            }
        }
    }
}
