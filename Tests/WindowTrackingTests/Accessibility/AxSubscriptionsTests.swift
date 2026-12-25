import Foundation
import Testing
@testable import WindowTracking

/// See docs/window-tracking/calls.md "Listening to an app".
struct AxSubscriptionsTests {
    private typealias Answers = [AxNotificationCapability: AxSubscriptions.Answer]

    private static func all(_ answer: AxSubscriptions.Answer) -> Answers {
        Dictionary(uniqueKeysWithValues: AxNotificationCapability.allCases.map { ($0, answer) })
    }

    /// The set every app gets subscribed to is closed, so a new notification fails here, which is the point.
    @Test func anAppIsOnlyEverAskedForTheseFive() {
        #expect(AxSubscriptions().owed == [.focusedWindowChanged, .mainWindowChanged, .titleChanged, .windowCreated, .elementDestroyed])
    }

    @Test func anAppThatGrantsEverythingIsAskedOnce() {
        var subscriptions = AxSubscriptions()
        #expect(subscriptions.roundEnded(Self.all(.subscribed)) == .nothingOwed)
        #expect(subscriptions.subscribed.count == 5)
        #expect(subscriptions.hasAnswered)
    }

    @Test func aRefusalLeavesOnlyThatOneOwed() {
        var subscriptions = AxSubscriptions(), answers = Self.all(.subscribed)
        answers[.titleChanged] = .refused
        #expect(subscriptions.roundEnded(answers) == .ask(after: 0.1, withNewObserver: false))
        #expect(subscriptions.owed == [.titleChanged])
        #expect(subscriptions.roundEnded([.titleChanged: .subscribed]) == .nothingOwed)
    }

    @Test func whatAnAppDoesNotHaveIsNeverAskedForAgain() {
        var subscriptions = AxSubscriptions(), answers = Self.all(.subscribed)
        answers[.titleChanged] = .unsupported
        #expect(subscriptions.roundEnded(answers) == .nothingOwed)
        #expect(!subscriptions.subscribed.contains(.titleChanged))
    }

    /// The round ends at the first call the app is too busy for, and the rest were not asked for.
    @Test func whatABusyAppWasNotAskedForStaysOwed() {
        var subscriptions = AxSubscriptions()
        _ = subscriptions.roundEnded([.focusedWindowChanged: .refused])
        #expect(subscriptions.owed.count == 5)
        #expect(!subscriptions.hasAnswered)
    }

    /// Also when no observer could be made, which is a round with no answers.
    @Test func theWaitsGrowAndThenOnlyATriggerAsks() {
        var subscriptions = AxSubscriptions()
        for wait in AxSubscriptions.waits {
            #expect(subscriptions.roundEnded([:]) == .ask(after: wait, withNewObserver: false))
        }
        #expect(subscriptions.roundEnded([:]) == .waitForATrigger(releasesObserver: false))
        // The app answers when the user comes back to it.
        #expect(subscriptions.roundEnded(Self.all(.subscribed)) == .nothingOwed)
    }

    @Test func aDeadElementCostsTheObserverAndEverythingSubscribedThroughIt() {
        var subscriptions = AxSubscriptions()
        var answers = Self.all(.subscribed)
        (answers[.titleChanged], answers[.windowCreated]) = (.unsupported, .refused)
        _ = subscriptions.roundEnded(answers)
        #expect(subscriptions.roundEnded([.windowCreated: .invalidObserver]) == .ask(after: 0.2, withNewObserver: true))
        #expect(subscriptions.subscribed.isEmpty)
        #expect(subscriptions.owed == [.focusedWindowChanged, .mainWindowChanged, .windowCreated, .elementDestroyed])
        #expect(subscriptions.hasAnswered, "it does not owe another first look at its windows")
    }

    /// Each new observer is granted some and then turns out dead.
    @Test func anAppThatKillsEveryObserverIsNotAskedWithoutEnd() {
        var subscriptions = AxSubscriptions(), answers = Self.all(.subscribed)
        answers[.elementDestroyed] = .invalidObserver
        for _ in AxSubscriptions.waits { _ = subscriptions.roundEnded(answers) }
        #expect(subscriptions.roundEnded(answers) == .waitForATrigger(releasesObserver: true))
    }
}
