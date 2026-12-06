import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 표시한 문장이 없는 사진은 누르지 않아도 그 페이지의 전체 문장을 펼친 채로 고른다.
@MainActor
@Suite
struct ReviewNoMarksTests {
    private static func noSentences(_ photoId: String, shotOrder: Int) -> ReviewPhoto {
        ReviewPhoto(
            photoId: photoId, shotOrder: shotOrder, status: .ready, sentenceCount: 0, otherSentenceCount: 0,
            marked: [], recommended: [])
    }

    @Test(
        "PICK-03 V1 표시 0개, 추천 0개, 이 페이지 문장 3개인 사진 → 처음부터 전체 문장 펼침(opensPageSentences), 문장을 받아 9줄, 6을 누르면 고른 범위 [6-6]이고 그대로 펼침. 대조군: 표시가 있는 사진 → 펼치지 않음 / 문장이 0개 → 펼치지 않음 / 읽는 중 → 펼치지 않음"
    )
    func noMarksOpensPageSentences() async throws {
        let photos = [
            ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
            Self.noSentences("ph_3", shotOrder: 3),
            ReviewFixtures.photo("ph_4", shotOrder: 4, status: .processing),
        ]
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences(marked: [], recommended: []))))
        let model = harness.model
        await model.onAppear()

        try #require(model.current?.photoId == "ph_1")
        #expect(model.rows.isEmpty)
        #expect(model.opensPageSentences)
        #expect(model.isShowingOtherSentences == false)

        #expect(await model.loadSentences())
        #expect(model.pageRows.map(\.range.start) == [1, 2, 3, 4, 5, 6, 7, 8, 9])
        #expect(model.pageRows.allSatisfy { !$0.isSelected })

        model.tapSentence(idx: 6)

        #expect(model.selection(photoId: "ph_1")?.ranges == [PickFixtures.range(6, 6)])
        #expect(model.opensPageSentences)

        // 대조군: 표시가 있는 사진
        model.showNext()
        try #require(model.current?.photoId == "ph_2")
        #expect(model.opensPageSentences == false)

        // 대조군: 문장이 0개
        model.showNext()
        try #require(model.current?.photoId == "ph_3")
        #expect(model.opensPageSentences == false)

        // 대조군: 읽는 중
        model.showNext()
        try #require(model.current?.photoId == "ph_4")
        #expect(model.opensPageSentences == false)
    }

    @Test(
        "PICK-03 V2 표시 없는 사진에 AI 추천이 와서 추천 7-7이 생김 → 펼침을 풀고 추천 줄과 펼침 줄 모양으로 돌아감. 대조군: 추천 받기 전 → 펼침, AI 추천 받기 버튼 그대로"
    )
    func recommendationArrivalCollapses() async throws {
        var waiting = ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready)
        waiting.recommendation = .none
        let arrived = ReviewFixtures.photo(
            "ph_1", shotOrder: 1, status: .ready, recommended: [ReviewFixtures.recommended(7)])
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh([waiting], pollAfterMs: nil), ReviewFixtures.fresh([arrived], pollAfterMs: nil))
        let harness = ReviewSelectHarness(reviewAPI: reviewAPI)
        let model = harness.model
        await model.onAppear()

        // 대조군: 받기 전
        #expect(model.opensPageSentences)
        #expect(model.recommendSlot == .button)

        await model.retry()

        #expect(model.opensPageSentences == false)
        #expect(model.rows.map(\.range) == [PickFixtures.range(7, 7)])
        #expect(model.rows.map(\.kind) == [.recommended])
    }
}
