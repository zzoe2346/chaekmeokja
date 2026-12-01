import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기 문구(SEO-229): 읽는 중, 못 읽음, 원본 보기, 마치기 안내와 실패. "소화" 문구 없음.
@MainActor
@Suite
struct ReviewStripCopyTests {
    @Test(
        "SEO-229 V7 카탈로그 → 읽는 중 \"표시한 문장을 찾고 있어요\", 못 읽음 본문 \"사진이 흐려서 표시한 문장을 찾지 못했어요\"(review 키에 \"어떻게 할까요\" 없음), 사진 줄 힌트 \"원본 보기\", 어느 값에도 \"소화\" 없음"
    )
    func catalogCopy() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["review.digesting"] == ["표시한 문장을 찾고 있어요"])
        #expect(catalog.koValues["review.unreadable.message"] == ["사진이 흐려서 표시한 문장을 찾지 못했어요"])
        #expect(catalog.koValues["review.openOriginalHint"] == ["원본 보기"])
        #expect(catalog.koValues["review.completeHintDigesting"] == ["다 읽으면 마칠 수 있어요"])

        let asking = catalog.koValues.filter { key, values in
            key.hasPrefix("review.") && values.contains { $0.contains("어떻게 할까요") }
        }
        #expect(asking.isEmpty, "\(asking.keys.sorted())")
        let digest = catalog.koValues.filter { _, values in values.contains { $0.contains("소화") } }
        #expect(digest.isEmpty, "\(digest.keys.sorted())")

        // 화면과 모델 코드(주석 뺌)에도 "소화" 글자가 없다.
        for name in ["ReviewView.swift", "ReviewModel.swift"] {
            let code = try #require(try DSSource.feature(named: name), "\(name)을 하나만 찾아야 한다")
            #expect(DSSource.count(of: "소화", in: code) == 0, "\(name)")
        }
    }

    @Test(
        "SEO-229 V8 다 읽은 사진과 processing 사진 → 마치기 꺼짐, 안내 \"다 읽으면 마칠 수 있어요\". 대조군: processing이 ready가 되면 마치기 켜짐, 안내 없음"
    )
    func completeHintWhileReading() async throws {
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .processing),
                ],
                pollAfterMs: 2000
            ))
        let harness = ReviewHarness(reviewAPI: reviewAPI)

        await harness.model.onAppear()

        #expect(harness.model.canComplete == false)
        #expect(harness.model.completeHint == "다 읽으면 마칠 수 있어요")

        // 대조군: processing → ready
        reviewAPI.script(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(2, 2)]),
                ],
                pollAfterMs: nil,
                etag: #""e2""#
            ))
        harness.clock.set(ReviewFixtures.after(seconds: 2))
        await harness.model.pollIfDue()

        try #require(reviewAPI.callCount == 2)
        #expect(harness.model.canComplete)
        #expect(harness.model.completeHint == nil)
    }

    @Test(
        "SEO-229 V9 마치기 500 → \"마치지 못했어요. 다시 해 주세요\". 대조군: 연결 실패 → \"인터넷에 연결되어 있지 않아요\", 409 IDEMPOTENCY_IN_PROGRESS → \"잠시 뒤에 다시 해 주세요\""
    )
    func completeFailureCopy() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewSaveAPI()
        saveAPI.scriptComplete(
            .failure(ReviewFixtures.serverError),
            .failure(ReviewSaveFixtures.offline),
            .failure(ReviewSaveFixtures.idempotencyInProgress)
        )
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(
                    sessionId: ReviewFixtures.sessionId, [ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1)])),
            saveAPI: saveAPI,
            upload: UploadQueueHarness(directory: directory)
        )
        let model = harness.model
        await model.onAppear()
        try #require(model.canComplete)

        await model.complete()

        #expect(saveAPI.completeCalls.count == 1)
        #expect(model.message == "마치지 못했어요. 다시 해 주세요")
        #expect(harness.routes.routes.isEmpty)

        // 대조군: 연결 실패
        await model.complete()

        #expect(saveAPI.completeCalls.count == 2)
        #expect(model.message == "인터넷에 연결되어 있지 않아요")

        // 대조군: 409 IDEMPOTENCY_IN_PROGRESS
        await model.complete()

        #expect(saveAPI.completeCalls.count == 3)
        #expect(model.message == "잠시 뒤에 다시 해 주세요")
        #expect(harness.routes.routes.isEmpty)
        #expect(harness.closes.count == 0)
    }
}
