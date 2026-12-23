import Testing
@testable import NicheCore

struct BubblePlacementLimitTests {
    @Test func aBubbleThatKeepsGoingBackIsLeftAlone() {
        var limit = BubblePlacementLimit()
        let answers = (0..<100).map { limit.next(window: 7, now: Double($0) * 0.004) }
        #expect(answers.prefix(BubblePlacementLimit.most).allSatisfy { $0 == .move })
        #expect(answers[BubblePlacementLimit.most] == .giveUp)
        #expect(answers.dropFirst(BubblePlacementLimit.most + 1).allSatisfy { $0 == .leave })
    }

    @Test func aStillBubbleAndAnotherOneAreMovedAgain() {
        var limit = BubblePlacementLimit()
        for i in 0..<20 { _ = limit.next(window: 7, now: Double(i) * 0.01) }
        #expect(limit.next(window: 8, now: 0.2) == .move)
        #expect(limit.next(window: 7, now: 0.2 + BubblePlacementLimit.quiet) == .move)
    }
}
