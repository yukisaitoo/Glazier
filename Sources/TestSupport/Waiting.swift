/// Waits until `isTrue`, for something that comes on a later turn of the main actor. Other tests share that and can hold
/// it for longer than any fixed wait, so this gives up only after ten seconds, and the test's own check then fails.
@MainActor
public func waitUntil(_ isTrue: () -> Bool) async throws {
    for _ in 0..<200 where !isTrue() { try await Task.sleep(for: .milliseconds(50)) }
}
