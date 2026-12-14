import APIClient
import Testing

@testable import Chaekmeokja

/// 예시 책 체험을 마치면 무엇을 골랐든 문장 3개(표시한 문장, AI 추천 문장, 그 밖의 첫 문장)가 한 문장씩 남는다.
@MainActor
@Suite
struct ReviewSampleCompleteTests {
    private static func ranges(_ indexes: [Int]) -> [ReviewRange] {
        indexes.map { ReviewRange(start: $0, end: $0) }
    }

    @Test(
        "문장 5개인 예시 책 체험을 마치면 → 표시한 문장, AI 추천 문장, 그 밖의 첫 문장이 한 문장씩 3개 저장되고 마치기 1번(표시한 문장이 2번·0번·3번 자리인 쪽 모두)",
        arguments: [
            (marked: 2, recommended: 3, expected: [0, 2, 3]),
            (marked: 0, recommended: 1, expected: [0, 1, 2]),
            (marked: 3, recommended: 0, expected: [0, 1, 3]),
        ]
    )
    func savesThreeByKind(page: (marked: Int, recommended: Int, expected: [Int])) async throws {
        let harness = ReviewSampleHarness(kind: .sample, marked: page.marked, recommended: page.recommended)
        await harness.open()

        await harness.model.complete()

        let draft = try #require(harness.saveAPI.drafts.last)
        #expect(draft.selections == Self.ranges(page.expected))
        #expect(draft.manualTexts == [])
        #expect(draft.skipped == false)
        #expect(harness.saveAPI.finishCount == 1)
    }

    @Test("표시한 문장과 AI 추천 문장을 묶어 둔 채 예시 책 체험을 마치면 → 묶음이 아니라 한 문장씩 3개가 저장된다")
    func mergedStillSavesSingles() async throws {
        let harness = ReviewSampleHarness(kind: .sample, marked: 2, recommended: 3)
        await harness.open()
        harness.model.toggle(ReviewRange(start: 3, end: 3))
        harness.model.join(ReviewRange(start: 2, end: 2), ReviewRange(start: 3, end: 3))
        #expect(harness.selected == [ReviewRange(start: 2, end: 3)])

        await harness.model.complete()

        let draft = try #require(harness.saveAPI.drafts.last)
        #expect(draft.selections == Self.ranges([0, 2, 3]))
    }

    @Test("표시한 문장을 빼고 그 밖의 문장 둘(1번, 4번)만 골라 예시 책 체험을 마쳐도 → 같은 3개(0번, 2번, 3번)가 저장된다")
    func picksDoNotChangeTheThree() async throws {
        let harness = ReviewSampleHarness(kind: .sample, marked: 2, recommended: 3)
        await harness.open()
        harness.model.toggle(ReviewRange(start: 2, end: 2))
        harness.model.toggle(ReviewRange(start: 1, end: 1))
        harness.model.toggle(ReviewRange(start: 4, end: 4))
        #expect(harness.selected == Self.ranges([1, 4]))

        await harness.model.complete()

        let draft = try #require(harness.saveAPI.drafts.last)
        #expect(draft.selections == Self.ranges([0, 2, 3]))
    }

    @Test("예시 책이 아닌 세션에서 AI 추천 문장을 더 골라 마치면 → 고른 둘만 저장된다(대조군)")
    func ownBookSavesWhatWasPicked() async throws {
        let harness = ReviewSampleHarness(kind: .ownBook, marked: 2, recommended: 3)
        await harness.open()
        harness.model.toggle(ReviewRange(start: 3, end: 3))

        await harness.model.complete()

        let draft = try #require(harness.saveAPI.drafts.last)
        #expect(draft.selections == Self.ranges([2, 3]))
        #expect(harness.saveAPI.finishCount == 1)
    }
}
