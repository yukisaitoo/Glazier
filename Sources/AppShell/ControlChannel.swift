#if DEBUG
import Actions
import Foundation

/// Lets a script run an action in the dev build that is already running, with no key press.
///
/// `--action <name>` starts a second copy. That copy posts a request as a distributed notification, the running
/// copy dispatches the action and posts a reply, and the second copy writes the reply to a file and quits.
/// Any process of the same user can post such a request, which is why release builds have no channel.
@MainActor
final class ControlChannel {
    struct Reply: Codable, Equatable {
        let action: String
        /// A `Dispatcher.Outcome`, or `unknownAction`, or `noReply` when no running copy answered.
        let outcome: String
        /// How many times the test action has run in the copy that answered.
        let testRuns: Int?
    }

    private let dispatcher: Dispatcher
    private let testRuns: () -> Int

    init(dispatcher: Dispatcher, testRuns: @escaping () -> Int) {
        self.dispatcher = dispatcher
        self.testRuns = testRuns
        DistributedNotificationCenter.default().addObserver(forName: Self.requestName, object: nil, queue: .main) { [weak self] request in
            guard let name = request.userInfo?["action"] as? String, let id = request.userInfo?["id"] as? String else { return }
            MainActor.assumeIsolated { self?.answer(name, id: id) }
        }
    }

    private func answer(_ name: String, id: String) {
        let outcome = Action(rawValue: name).map { dispatcher.dispatch($0, from: .controlChannel).rawValue } ?? "unknownAction"
        let reply: [String: Any] = ["id": id, "outcome": outcome, "testRuns": testRuns()]
        Self.post(Self.replyName, reply)
    }

    /// Asks the running copy to run an action and waits for its reply.
    static func send(_ action: String, timeout: Duration = .seconds(3)) async -> Reply {
        let id = UUID().uuidString
        let pending = PendingReply()
        let center = DistributedNotificationCenter.default()
        let observer = center.addObserver(forName: replyName, object: nil, queue: .main) { reply in
            guard reply.userInfo?["id"] as? String == id, let outcome = reply.userInfo?["outcome"] as? String else { return }
            let testRuns = reply.userInfo?["testRuns"] as? Int
            MainActor.assumeIsolated { pending.finish(Reply(action: action, outcome: outcome, testRuns: testRuns)) }
        }
        defer { center.removeObserver(observer) }
        let deadline = Task {
            try? await Task.sleep(for: timeout)
            pending.finish(Reply(action: action, outcome: "noReply", testRuns: nil))
        }
        defer { deadline.cancel() }
        post(requestName, ["action": action, "id": id])
        return await pending.value()
    }

    // The names carry the bundle ID, so a dev build and a release build never hear each other.
    private static let requestName = Notification.Name("\(Bundle.main.bundleIdentifier ?? "Glazier").control.request")
    private static let replyName = Notification.Name("\(Bundle.main.bundleIdentifier ?? "Glazier").control.reply")

    private static func post(_ name: Notification.Name, _ userInfo: [String: Any]) {
        // deliverImmediately: without it an app that is not active gets a distributed notification only once it becomes
        // active. See docs/research/input.md "A distributed notification is held back from an inactive app".
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: userInfo, deliverImmediately: true)
    }
}

/// The first reply wins. Later ones, and the deadline after a reply, are ignored.
@MainActor
private final class PendingReply {
    private var reply: ControlChannel.Reply?
    private var waiter: CheckedContinuation<ControlChannel.Reply, Never>?

    func finish(_ value: ControlChannel.Reply) {
        guard reply == nil else { return }
        reply = value
        waiter?.resume(returning: value)
        waiter = nil
    }

    func value() async -> ControlChannel.Reply {
        if let reply { return reply }
        return await withCheckedContinuation { waiter = $0 }
    }
}
#endif
