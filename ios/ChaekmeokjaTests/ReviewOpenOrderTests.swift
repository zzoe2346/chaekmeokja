import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기를 열 때와 "다음 사진"이 고르는 사진(SEO-229): 다 읽은(또는 못 읽은) 사진 중 아직 안 본 첫 사진.
@MainActor
@Suite
struct ReviewOpenOrderTests {
    @Test(
        "SEO-229 V4 사진 processing·queued·low_ocr·ready로 열기 → 3번째(low_ocr), 다음 사진 → 4번째, 그다음 \"마치기\". 대조군: 모두 읽는 중이면 1번째 사진"
    )
    func opensFirstReadPhoto() async throws {
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo("ph_1", shotOrder: 1, status: .processing),
                        ReviewFixtures.photo("ph_2", shotOrder: 2, status: .queued),
                        ReviewFixtures.photo("ph_3", shotOrder: 3, status: .lowOcr),
                        ReviewFixtures.photo(
                            "ph_4", shotOrder: 4, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ],
                    pollAfterMs: 2000
                )))

        await harness.model.onAppear()

        #expect(harness.model.index == 2)
        #expect(harness.model.current?.photoId == "ph_3")
        #expect(harness.model.nextButtonText == "다음 사진")

        await harness.model.next()

        #expect(harness.model.current?.photoId == "ph_4")
        #expect(harness.model.nextButtonText == "마치기")

        // 대조군: 모두 읽는 중
        let reading = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo("ph_1", shotOrder: 1, status: .processing),
                        ReviewFixtures.photo("ph_2", shotOrder: 2, status: .queued),
                    ],
                    pollAfterMs: 2000
                )))

        await reading.model.onAppear()

        #expect(reading.model.index == 0)
        #expect(reading.model.current?.photoId == "ph_1")
    }

    @Test(
        "SEO-229 V5 ready·processing·processing에서 다음 사진 두 번 → 2번째, 3번째(안 본 다 읽은 사진 없음). 2번째가 ready가 되면 3번째에서 다음 사진 → 2번째(읽는 중에 본 것은 안 본 것). 대조군: 바뀌기 전 3번째는 \"마치기\""
    )
    func nextGoesToUnseenReadPhoto() async throws {
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .processing),
                    ReviewFixtures.photo("ph_3", shotOrder: 3, status: .processing),
                ],
                pollAfterMs: 2000
            ))
        let harness = ReviewHarness(reviewAPI: reviewAPI)
        let model = harness.model

        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        #expect(model.nextButtonText == "다음 사진")

        await model.next()
        #expect(model.current?.photoId == "ph_2")
        #expect(model.nextButtonText == "다음 사진")

        await model.next()
        #expect(model.current?.photoId == "ph_3")
        // 대조군: 안 본 다 읽은 사진도, 다음 자리도 없음
        #expect(model.nextButtonText == "마치기")

        reviewAPI.script(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(2, 2)]),
                    ReviewFixtures.photo("ph_3", shotOrder: 3, status: .processing),
                ],
                pollAfterMs: 2000,
                etag: #""e2""#
            ))
        harness.clock.set(ReviewFixtures.after(seconds: 2))
        await model.pollIfDue()

        try #require(reviewAPI.callCount == 2)
        #expect(model.current?.photoId == "ph_3")
        #expect(model.nextButtonText == "다음 사진")

        await model.next()

        #expect(model.current?.photoId == "ph_2")
        #expect(model.index == 1)
        // 안 본 다 읽은 사진이 없으면 다음 자리(3번째)
        #expect(model.nextButtonText == "다음 사진")

        await model.next()

        #expect(model.current?.photoId == "ph_3")
    }
}
