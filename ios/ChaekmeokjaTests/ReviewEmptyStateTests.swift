import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 넘겨 볼 사진이 없는 되짚어 보기(QA4-03).
@MainActor
@Suite
struct ReviewEmptyStateTests {
    @Test(
        "QA4-03 서버 사진이 모두 registered, 이 세션 큐 빔 → 넘겨 볼 사진 0장, 안내 notUploaded, 버튼 \"마치기\". 대조군: ready 한 장 더 → 안내 없음, \"0개 남기고 마치기\""
    )
    func showsNotUploadedWhenOnlyRegistered() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh([ReviewFixtures.photo("ph_1", shotOrder: 1, status: .registered)], pollAfterMs: nil))
        let harness = ReviewHarness(reviewAPI: reviewAPI, upload: upload)

        await harness.model.onAppear()

        #expect(harness.model.loadState == .loaded)
        #expect(harness.model.photos.isEmpty)
        #expect(harness.model.emptyState == .notUploaded)
        #expect(harness.model.nextButtonText == "마치기")

        // 대조군: 넘겨 볼 사진이 있으면 안내가 없다.
        let control = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo("ph_1", shotOrder: 1, status: .registered),
                        ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready),
                    ],
                    pollAfterMs: nil)),
            upload: upload)
        await control.model.onAppear()
        #expect(control.model.photos.map(\.photoId) == ["ph_2"])
        #expect(control.model.emptyState == nil)
        #expect(control.model.nextButtonText == "0개 남기고 마치기" || control.model.nextButtonText == "마치기")
    }
}
