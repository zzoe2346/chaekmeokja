import APIClient
import Testing

@testable import Chaekmeokja

/// 홈 체험 카드로 연 연습 자리: 주 버튼은 "닫기"이고, AI 추천 요청과 쪽수 저장도 서버로 보내지 않는다.
@MainActor
@Suite
struct ReviewPracticeQuietTests {
    private struct Harness {
        let model: ReviewModel
        let recommendAPI: FakeReviewRecommendAPI
        let photosAPI: PageDeleteFakePhotosAPI
    }

    /// 다 읽은 쪽 한 장(2번 문장 표시, AI 추천은 아직 받지 않음)의 예시 책 되짚어 보기.
    private static func harness(practice: Bool) -> Harness {
        let sessionId = ReviewSampleFixtures.sessionId
        var photo = ReviewFixtures.photo(
            "ph_sample", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(2, 2)])
        photo.recommendation = .none
        let recommendAPI = FakeReviewRecommendAPI(.success(.pending))
        let photosAPI = PageDeleteFakePhotosAPI(results: [.success(158)])
        let model = ReviewModel(
            sessionId: sessionId,
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: sessionId, [photo])),
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(
                photosAPI: photosAPI, fetcher: EphemeralImageFetcher(), now: { MySentencesFixtures.now }),
            uploadQueue: nil,
            onClose: {},
            revealStep: .zero,
            recommendAPI: recommendAPI,
            isSample: true,
            isPractice: practice
        )
        return Harness(model: model, recommendAPI: recommendAPI, photosAPI: photosAPI)
    }

    @Test("연습 자리의 마지막 단계 주 버튼 글자 → \"닫기\". 대조군: 연습이 아닌 예시 책 체험은 \"마치기\"")
    func practiceLastStepButtonSaysClose() async throws {
        let practice = ReviewSampleHarness(kind: .practice)
        await practice.open()
        try #require(practice.model.isLastStep)
        #expect(practice.model.nextButtonText == "닫기")

        // 대조군
        let sample = ReviewSampleHarness(kind: .sample)
        await sample.open()
        try #require(sample.model.isLastStep)
        #expect(sample.model.nextButtonText == "마치기")
    }

    @Test(
        "AI 추천 받기 버튼이 보이는 연습 자리에서 requestRecommendation() → 추천 요청 0번. 대조군: 연습이 아닌 예시 책 체험은 요청 1번(ss_sample ph_sample)"
    )
    func practiceDoesNotRequestRecommendation() async throws {
        let practice = Self.harness(practice: true)
        await practice.model.onAppear()
        try #require(practice.model.recommendSlot == .button)

        await practice.model.requestRecommendation()

        #expect(practice.recommendAPI.calls.isEmpty)

        // 대조군
        let sample = Self.harness(practice: false)
        await sample.model.onAppear()
        try #require(sample.model.recommendSlot == .button)

        await sample.model.requestRecommendation()

        #expect(sample.recommendAPI.calls == ["ss_sample ph_sample"])
    }

    @Test(
        "연습 자리에서 changePageNumber(photoId: ph_sample, text: \"158\") → 쪽수 저장 0번. 대조군: 연습이 아닌 예시 책 체험은 저장 1번(ph_sample, 158)"
    )
    func practiceDoesNotSavePageNumber() async {
        let practice = Self.harness(practice: true)
        await practice.model.onAppear()

        await practice.model.changePageNumber(photoId: "ph_sample", text: "158")

        #expect(practice.photosAPI.calls.isEmpty)

        // 대조군
        let sample = Self.harness(practice: false)
        await sample.model.onAppear()

        await sample.model.changePageNumber(photoId: "ph_sample", text: "158")

        #expect(sample.photosAPI.calls == [PageDeletePageCall(photoId: "ph_sample", page: 158)])
    }
}
