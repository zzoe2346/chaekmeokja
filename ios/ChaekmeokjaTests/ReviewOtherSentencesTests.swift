import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewOtherSentencesTests {
    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    @Test(
        "REV-14 V53 다른 문장 펼침 → GET /photos/{id}/sentences 1번. 선택 {[3,4]}에서 5를 누름 → {[3,5]} / 9를 누름 → {[3,4], [9,9]} / 4를 누름 → {} / 2를 누름 → {[2,4]}. {[3,4], [6,7]}에서 5를 누름 → {[3,7]}. 대조군: 펼치지 않음 → 0번"
    )
    func tapSentenceInOtherSentences() async throws {
        // 사진마다 처음 선택이 같도록 한 장에 한 번씩 누른다.
        let photos = [
            ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
            ReviewFixtures.photo("ph_3", shotOrder: 3, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
            ReviewFixtures.photo("ph_4", shotOrder: 4, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
            ReviewFixtures.photo(
                "ph_5", shotOrder: 5, status: .ready,
                marked: [ReviewFixtures.marked(3, 4), ReviewFixtures.marked(6, 7)]),
        ]
        let sentences = ReviewSelectFixtures.sentences()
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(sentences)))
        let model = harness.model

        await model.onAppear()

        try #require(model.current?.photoId == "ph_1")
        #expect(model.isShowingOtherSentences == false)
        #expect(harness.sentencesAPI.callCount == 0)

        // 펼침 → 1번, idx 순
        await model.showOtherSentences()

        #expect(harness.sentencesAPI.calls == ["ph_1"])
        #expect(model.isShowingOtherSentences == true)
        #expect(model.otherSentences.map(\.idx) == [1, 2, 3, 4, 5, 6, 7, 8, 9])
        #expect(model.otherSentences == sentences)

        // 접었다 다시 펼쳐도 같은 사진은 다시 부르지 않는다
        model.hideOtherSentences()
        #expect(model.isShowingOtherSentences == false)
        await model.showOtherSentences()
        #expect(harness.sentencesAPI.callCount == 1)

        // {[3,4]}에서 5 → {[3,5]}
        model.tapSentence(idx: 5)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])

        // {[3,4]}에서 9 → {[3,4], [9,9]}
        model.hideOtherSentences()
        model.showNext()
        try #require(model.current?.photoId == "ph_2")
        await model.showOtherSentences()
        model.tapSentence(idx: 9)
        #expect(model.selection(photoId: "ph_2")?.ranges == [Self.range(3, 4), Self.range(9, 9)])
        #expect(model.nextButtonText == "2개 남기고 다음 사진" || model.nextButtonText == "다음 사진")

        // {[3,4]}에서 4 → {}
        model.hideOtherSentences()
        model.showNext()
        try #require(model.current?.photoId == "ph_3")
        await model.showOtherSentences()
        model.tapSentence(idx: 4)
        #expect(model.selection(photoId: "ph_3")?.ranges == [])
        #expect(model.nextButtonText == "0개 남기고 다음 사진" || model.nextButtonText == "다음 사진")

        // {[3,4]}에서 2 → {[2,4]}
        model.hideOtherSentences()
        model.showNext()
        try #require(model.current?.photoId == "ph_4")
        await model.showOtherSentences()
        model.tapSentence(idx: 2)
        #expect(model.selection(photoId: "ph_4")?.ranges == [Self.range(2, 4)])

        // {[3,4], [6,7]}에서 5 → {[3,7]}
        model.hideOtherSentences()
        model.showNext()
        try #require(model.current?.photoId == "ph_5")
        await model.showOtherSentences()
        model.tapSentence(idx: 5)
        #expect(model.selection(photoId: "ph_5")?.ranges == [Self.range(3, 7)])
        #expect(model.nextButtonText == "1개 남기고 마치기" || model.nextButtonText == "마치기")

        #expect(harness.sentencesAPI.calls == ["ph_1", "ph_2", "ph_3", "ph_4", "ph_5"])

        // 대조군: 펼치지 않음 → 0번
        let control = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(sentences)))

        await control.model.onAppear()
        control.model.showNext()

        try #require(control.model.current?.photoId == "ph_2")
        #expect(control.model.isShowingOtherSentences == false)
        #expect(control.sentencesAPI.callCount == 0)
    }
}
