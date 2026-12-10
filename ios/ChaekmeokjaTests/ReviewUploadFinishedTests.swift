import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기가 열릴 때 아직 올라가던 사진(스캔 "완료" 직후). 서버는 그 사진을 `registered`로 주고 `pollAfterMs`를 주지 않는다.
@MainActor
@Suite
struct ReviewUploadFinishedTests {
    @Test(
        "열릴 때 큐에 올라가던 1장, 서버는 registered뿐(pollAfterMs 없음) → 그 사진이 다 올라간 뒤 틱에서 목록을 다시 받아 사진이 보인다. 안내 notUploaded가 남지 않는다. 대조군: 올라가는 중이면 다시 받지 않는다"
    )
    func refetchesWhenUploadFinishes() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let meta = try await ReviewQueueSeed.photo(
            upload, sessionId: ReviewFixtures.sessionId, shotOrder: 1, photoId: "ph_1")
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh([ReviewFixtures.photo("ph_1", shotOrder: 1, status: .registered)], pollAfterMs: nil),
            ReviewFixtures.fresh([ReviewFixtures.photo("ph_1", shotOrder: 1, status: .queued)], pollAfterMs: 1_000))
        let harness = ReviewHarness(reviewAPI: reviewAPI, upload: upload)

        await harness.model.onAppear()
        #expect(harness.model.emptyState == .uploading)

        // 대조군: 아직 올라가는 중인 틱은 목록을 다시 받지 않는다.
        await harness.model.pollIfDue()
        #expect(reviewAPI.callCount == 1)

        await upload.finishUpload(key: meta.key, succeeded: true)
        await harness.model.pollIfDue()

        #expect(reviewAPI.callCount == 2)
        #expect(harness.model.photos.map(\.photoId) == ["ph_1"])
        #expect(harness.model.emptyState == nil)
    }
}
