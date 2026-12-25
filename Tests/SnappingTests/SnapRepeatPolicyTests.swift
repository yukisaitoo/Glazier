import CoreGraphics
@testable import Snapping
import Testing

struct SnapRepeatPolicyTests {
    private func entry(_ layout: SnapLayout, count: Int) -> SnapHistory.Entry {
        SnapHistory.Entry(layout: layout, frame: .zero, count: count, sizeBefore: .zero)
    }

    @Test func theFirstPressGivesAHalf() {
        #expect(SnapRepeatPolicy.fraction(for: .leftHalf, after: nil, cyclesSizes: true) == .half)
    }

    @Test(arguments: [SnapLayout.leftHalf, .rightHalf, .topHalf, .bottomHalf])
    func aRepeatedPressGoesToTwoThirdsThenOneThirdThenAHalfAgain(layout: SnapLayout) {
        let sizes = (1...6).map { SnapRepeatPolicy.fraction(for: layout, after: entry(layout, count: $0), cyclesSizes: true) }
        #expect(sizes == [.twoThirds, .oneThird, .half, .twoThirds, .oneThird, .half])
    }

    @Test func aPressOfAnotherLayoutStartsAtAHalf() {
        #expect(SnapRepeatPolicy.fraction(for: .rightHalf, after: entry(.leftHalf, count: 2), cyclesSizes: true) == .half)
    }

    @Test func withCyclingOffEveryPressGivesAHalf() {
        #expect(SnapRepeatPolicy.fraction(for: .leftHalf, after: entry(.leftHalf, count: 1), cyclesSizes: false) == .half)
    }

    @Test func fillTheScreenDoesNotCycle() {
        #expect(SnapRepeatPolicy.fraction(for: .fill, after: entry(.fill, count: 1), cyclesSizes: true) == .half)
        #expect(!SnapLayout.fill.canCycleSize)
    }
}
