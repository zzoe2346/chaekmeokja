import APIClient
import Testing

@testable import Chaekmeokja

/// 예시 책 체험에서 표시한 문장에 매긴 별(울림)은 마친 뒤 그 문장의 highlightId로 저장된다.
/// 체험은 고른 것과 상관없이 문장 3개를 남기므로, 마치기 응답의 highlightIds는 저장한 3개 범위 순서와 같다.
@MainActor
@Suite
struct ReviewSampleFeelingTests {
    private struct Harness {
        let model: ReviewModel
        let saveAPI: FakeReviewFinishAPI
        let feelings: ReviewFeelingRecorder
        let routes: ReviewRouteRecorder
    }

    /// 문장 5개(0~4)인 쪽 한 장의 예시 책 체험. 마치기 응답은 [hl_a, hl_b, hl_c].
    private static func sample(marked: Int, recommended: Int) -> Harness {
        let saveAPI = FakeReviewFinishAPI()
        saveAPI.scriptFinish(.success(ReviewCompletion(highlightIds: ["hl_a", "hl_b", "hl_c"])))
        let feelings = ReviewFeelingRecorder()
        let routes = ReviewRouteRecorder()
        let sessionId = ReviewSampleFixtures.sessionId
        let photosAPI = NoPhotosAPI()
        let model = ReviewModel(
            sessionId: sessionId,
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(
                    sessionId: sessionId, [ReviewSampleFixtures.photo(marked: marked, recommended: recommended)])),
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(
                photosAPI: photosAPI, fetcher: EphemeralImageFetcher(), now: { MySentencesFixtures.now }),
            uploadQueue: nil,
            onClose: {},
            sentencesAPI: FakeReviewSentencesAPI(
                .success(ReviewSampleFixtures.sentences(marked: marked, recommended: recommended))),
            saveAPI: saveAPI,
            onRoute: { routes.route($0) },
            saveFeeling: { highlightId, rating in feelings.save(highlightId, rating) },
            isSample: true
        )
        return Harness(model: model, saveAPI: saveAPI, feelings: feelings, routes: routes)
    }

    @Test(
        "예시 책 체험에서 표시한 문장에만 별 4를 매기고 마치면(응답 hl_a, hl_b, hl_c) → 저장한 3개 범위 중 표시한 문장 자리의 ID 하나에만 울림 4가 저장된다(표시한 문장이 가운데·끝·맨 앞인 쪽). 별을 매기지 않은 두 문장은 저장 호출이 없다",
        arguments: [
            (marked: 2, recommended: 3, expected: "hl_b"),
            (marked: 3, recommended: 0, expected: "hl_c"),
            (marked: 0, recommended: 1, expected: "hl_a"),
        ]
    )
    func markedStarIsSavedToItsHighlight(page: (marked: Int, recommended: Int, expected: String)) async throws {
        let harness = Self.sample(marked: page.marked, recommended: page.recommended)
        await harness.model.onAppear()
        await harness.model.loadSentences()
        harness.model.setLevel(4, for: ReviewRange(start: page.marked, end: page.marked))

        await harness.model.complete()

        try #require(harness.saveAPI.finishCalls.count == 1)
        #expect(harness.feelings.calls == [ReviewFeelingRecorder.Call(highlightId: page.expected, rating: 4)])
        #expect(harness.routes.routes == [.summary(sessionId: "ss_sample")])
    }

    @Test("예시 책 체험에서 별을 하나도 매기지 않고 마치면 → 마치기 1번, 울림 저장 호출 0번(대조군)")
    func noStarNoFeelingSave() async throws {
        let harness = Self.sample(marked: 2, recommended: 3)
        await harness.model.onAppear()
        await harness.model.loadSentences()

        await harness.model.complete()

        #expect(harness.saveAPI.finishCalls.count == 1)
        #expect(harness.feelings.calls.isEmpty)
    }
}
