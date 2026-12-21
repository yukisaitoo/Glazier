import CoreGraphics
@testable import Snapping
import Testing

struct DragInboxTests {
    private func sample(_ kind: DragSample.Kind, x: CGFloat = 0) -> DragSample {
        DragSample(kind: kind, point: CGPoint(x: x, y: 0))
    }

    @Test func onlyTheFirstSampleAsksForADrain() {
        let inbox = DragInbox()
        #expect(inbox.add(sample(.down)))
        #expect(!inbox.add(sample(.dragged)))
        #expect(inbox.drain().count == 2)
        #expect(inbox.add(sample(.upped)))
    }

    @Test func aDragSampleStillWaitingIsReplacedByTheNext() {
        let inbox = DragInbox()
        _ = inbox.add(sample(.down))
        for x in 1...5 { _ = inbox.add(sample(.dragged, x: CGFloat(x))) }
        let waiting = inbox.drain()
        #expect(waiting.map(\.kind) == [.down, .dragged])
        #expect(waiting.last?.point.x == 5)
    }

    @Test func aMouseUpIsNeverDroppedAndKeepsItsPlace() {
        let inbox = DragInbox()
        _ = inbox.add(sample(.dragged, x: 1))
        _ = inbox.add(sample(.upped))
        _ = inbox.add(sample(.down))
        _ = inbox.add(sample(.dragged, x: 2))
        #expect(inbox.drain().map(\.kind) == [.dragged, .upped, .down, .dragged])
        #expect(inbox.drain().isEmpty)
    }
}
