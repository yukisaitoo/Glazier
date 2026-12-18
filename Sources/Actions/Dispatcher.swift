import Foundation
import os

/// The one place every action passes through, whatever asked for it.
@MainActor
public final class Dispatcher {
    public enum Outcome: String, Sendable {
        case ran
        case noHandler
    }

    private var handlers: [Action: () -> Void] = [:]
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "actions")

    public init() {}

    /// The code that owns an action says here what the action does. A later call for the same action replaces the earlier one.
    public func setHandler(for action: Action, _ handler: @escaping () -> Void) {
        handlers[action] = handler
    }

    public func removeHandler(for action: Action) {
        handlers[action] = nil
    }

    @discardableResult
    public func dispatch(_ action: Action, from source: Action.Source) -> Outcome {
        let outcome: Outcome = handlers[action] == nil ? .noHandler : .ran
        log.info("\(action.rawValue, privacy: .public) from \(source.rawValue, privacy: .public): \(outcome.rawValue, privacy: .public)")
        handlers[action]?()
        return outcome
    }
}
