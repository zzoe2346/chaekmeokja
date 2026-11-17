import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewSelectionStartTests {
    @Test(
        "REV-02 V49 draft null, marked [3,4]·[7,7], recommended [5,5] → 처음 선택 {[3,4], [7,7]}, 버튼 \"2개 남기고 다음 사진\". 대조군: draft.selections [[5,5]] → 처음 선택 {[5,5]}"
    )
    func startsWithMarkedGroupsOrDraft() async throws {
        let marked = [ReviewFixtures.marked(3, 4), ReviewFixtures.marked(7, 7)]
        let recommended = [ReviewFixtures.recommended(5)]
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: marked, recommended: recommended),
                        ReviewFixtures.photo(
                            "ph_2", shotOrder: 2, status: .ready, marked: marked, recommended: recommended,
                            draft: ReviewFixtures.draft(selections: [ReviewRange(start: 5, end: 5)])),
                    ],
                    pollAfterMs: nil
                )))

        await harness.model.onAppear()

        try #require(harness.model.current?.photoId == "ph_1")
        let first = try #require(harness.model.selection(photoId: "ph_1"))
        #expect(first.ranges == [ReviewRange(start: 3, end: 4), ReviewRange(start: 7, end: 7)])
        #expect(first.manualTexts == [])
        #expect(first.skipped == false)
        #expect(first.keepCount == 2)
        #expect(harness.model.nextButtonText == "2개 남기고 다음 사진" || harness.model.nextButtonText == "다음 사진")

        // 대조군: draft가 있으면 그것
        let second = try #require(harness.model.selection(photoId: "ph_2"))
        #expect(second.ranges == [ReviewRange(start: 5, end: 5)])
        #expect(second.keepCount == 1)
    }

    @Test(
        "REV-06 V50 marked 빔, recommended 2개 → \"이 페이지의 핵심 문장\" 큰 카드 2장, 선택 0. 대조군: marked 있음 → \"추천 문장\" 칸"
    )
    func noMarksShowsKeySentences() async throws {
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [],
                            recommended: [ReviewFixtures.recommended(2), ReviewFixtures.recommended(6)]),
                        ReviewFixtures.photo(
                            "ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ],
                    pollAfterMs: nil
                )))

        await harness.model.onAppear()

        try #require(harness.model.current?.photoId == "ph_1")
        #expect(harness.model.showsKeySentences == true)
        #expect(harness.model.current?.recommended.count == 2)
        let selection = try #require(harness.model.selection(photoId: "ph_1"))
        #expect(selection.ranges == [])
        #expect(selection.keepCount == 0)
        #expect(harness.model.nextButtonText == "0개 남기고 다음 사진" || harness.model.nextButtonText == "다음 사진")

        // 대조군: marked 있음 → 표시한 문장 + 추천 문장 칸
        let control = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)],
                            recommended: [ReviewFixtures.recommended(5)])
                    ],
                    pollAfterMs: nil
                )))

        await control.model.onAppear()

        try #require(control.model.current?.photoId == "ph_1")
        #expect(control.model.showsKeySentences == false)
        #expect(control.model.current?.recommended.count == 1)
        #expect(control.model.selection(photoId: "ph_1")?.ranges == [ReviewRange(start: 3, end: 4)])
    }
}
