import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewLoadTests {
    @Test(
        "REV-01 V45 사진 4장(ready, low_ocr, processing, registered), 이 세션 큐 빔 → 넘겨 볼 사진 3장(shotOrder 순), \"1 / 3\", 띠 상태 [다 읽음, 못 읽음, 읽는 중], 업로드 띠 없음, 마치기 꺼짐(\"다 읽으면 마칠 수 있어요\"). 대조군: 다시 부른 응답에서 processing이 ready → 띠 [다 읽음, 못 읽음, 다 읽음], 마치기 켜짐"
    )
    func showsAnalyzedPhotosAndProgress() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo("ph_3", shotOrder: 3, status: .processing),
                    ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_4", shotOrder: 4, status: .registered),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .lowOcr),
                ],
                pollAfterMs: 2000
            ))
        let harness = ReviewHarness(reviewAPI: reviewAPI, upload: upload)
        try #require(await upload.queue.pendingCount(sessionId: ReviewFixtures.sessionId) == 0)

        await harness.model.onAppear()

        #expect(reviewAPI.calls == [ReviewLoadCall(sessionId: "se_1", ifNoneMatch: nil)])
        #expect(harness.model.loadState == .loaded)
        #expect(harness.model.loadMessage == nil)
        #expect(harness.model.photos.map(\.photoId) == ["ph_1", "ph_2", "ph_3"])
        #expect(harness.model.index == 0)
        #expect(harness.model.current?.photoId == "ph_1")
        #expect(harness.model.positionText == "1 / 3")
        #expect(harness.model.stripCells.map(\.status) == [.done, .unreadable, .reading])
        #expect(harness.model.stripCells.count == 3)
        #expect(harness.model.canComplete == false)
        #expect(harness.model.completeHint == "다 읽으면 마칠 수 있어요")

        // 대조군: 다시 부른 응답에서 processing → ready. 서버 progress는 registered까지 세어 3 / 4다
        reviewAPI.script(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .lowOcr),
                    ReviewFixtures.photo("ph_3", shotOrder: 3, status: .ready, marked: [ReviewFixtures.marked(2, 2)]),
                    ReviewFixtures.photo("ph_4", shotOrder: 4, status: .registered),
                ],
                pollAfterMs: nil,
                etag: #""e2""#
            ))
        harness.clock.set(ReviewFixtures.after(seconds: 2))
        await harness.model.pollIfDue()

        try #require(reviewAPI.callCount == 2)
        #expect(harness.model.photos.map(\.photoId) == ["ph_1", "ph_2", "ph_3"])
        #expect(harness.model.photos.map(\.status) == [.ready, .lowOcr, .ready])
        #expect(harness.model.positionText == "1 / 3")
        #expect(harness.model.stripCells.map(\.status) == [.done, .unreadable, .done])
        #expect(harness.model.stripCells.count == 3)
        #expect(harness.model.canComplete == true)
        #expect(harness.model.completeHint == nil)
    }

    @Test(
        "REV-15 V46 이 세션 큐에 put 1장 → \"1장 올리는 중\", 마치기 꺼짐(\"다 올라가면 마칠 수 있어요. 닫아도 이어서 하기에 남아요\"). 대조군: 다른 세션 큐에만 1장 → 띠 없음, 마치기 켜짐"
    )
    func uploadingPhotoBlocksComplete() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let meta = try await ReviewQueueSeed.photo(
            upload, sessionId: ReviewFixtures.sessionId, shotOrder: 2, photoId: "ph_q2")
        try #require(await upload.item(meta.key)?.state == .put)
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo("ph_q2", shotOrder: 2, status: .registered),
                    ],
                    pollAfterMs: nil
                )),
            upload: upload
        )

        await harness.model.onAppear()

        #expect(harness.model.loadState == .loaded)
        #expect(harness.model.stripCells.map(\.status) == [.done, .uploading])
        #expect(harness.model.canComplete == false)
        #expect(harness.model.completeHint == "다 올라가면 마칠 수 있어요. 닫아도 이어서 하기에 남아요")

        // 대조군: 다른 세션 큐에만 1장
        let otherDirectory = UploadQueueDirectory()
        defer { otherDirectory.tearDown() }
        let otherUpload = UploadQueueHarness(directory: otherDirectory)
        let otherMeta = try await ReviewQueueSeed.photo(
            otherUpload, sessionId: "se_other", shotOrder: 1, photoId: "ph_other")
        try #require(await otherUpload.item(otherMeta.key)?.state == .put)
        let control = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])
                    ],
                    pollAfterMs: nil
                )),
            upload: otherUpload
        )

        await control.model.onAppear()

        #expect(control.model.loadState == .loaded)
        #expect(control.model.stripCells.map(\.status) == [.done])
        #expect(control.model.canComplete == true)
        #expect(control.model.completeHint == nil)
    }

    @Test("REV-01 V48 연결 실패 → \"되짚어 볼 문장을 불러오지 못했어요\" / 500 → \"불러오지 못했어요\"와 다시 해 보기")
    func loadFailureMessages() async throws {
        let offline = ReviewHarness(reviewAPI: FakeReviewAPI(.failure(ReviewFixtures.offline)))

        await offline.model.onAppear()

        #expect(offline.model.loadState == .offline)
        #expect(offline.model.loadMessage == "되짚어 볼 문장을 불러오지 못했어요")
        #expect(offline.model.photos.isEmpty)

        // 500 → 불러오지 못했어요, 다시 해 보기
        let failingAPI = FakeReviewAPI(.failure(ReviewFixtures.serverError))
        let failing = ReviewHarness(reviewAPI: failingAPI)

        await failing.model.onAppear()

        #expect(failing.model.loadState == .failed)
        #expect(failing.model.loadMessage == "되짚어 볼 문장을 불러오지 못했어요")
        #expect(failing.model.photos.isEmpty)

        failingAPI.script(
            ReviewFixtures.fresh(
                [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                pollAfterMs: nil
            ))
        await failing.model.retry()

        #expect(failingAPI.callCount == 2)
        #expect(failing.model.loadState == .loaded)
        #expect(failing.model.loadMessage == nil)
        #expect(failing.model.photos.map(\.photoId) == ["ph_1"])
    }
}
