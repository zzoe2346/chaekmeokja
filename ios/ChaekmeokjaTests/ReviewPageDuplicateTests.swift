import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewPageDuplicateTests {
    @Test("CAP-06 V9 원본 보기 쪽수 저장 응답 전 같은 사진에 다시 저장 → PATCH 1번. 대조군: 응답 뒤 다시 저장 → PATCH 2번")
    func savesPageOnceWhileRequesting() async throws {
        let photosAPI = PageDeleteFakePhotosAPI(results: [.success(158), .success(200)], holdFirst: true)
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                    pollAfterMs: nil
                )),
            photosAPI: photosAPI
        )
        await harness.model.onAppear()

        let first = Task { await harness.model.changePageNumber(photoId: "ph_1", text: "158") }
        await Self.waitForCalls(photosAPI, 1)
        try #require(photosAPI.callCount == 1)

        // 응답 전 같은 사진에 다시 저장 → 합 1번
        await harness.model.changePageNumber(photoId: "ph_1", text: "158")
        #expect(photosAPI.callCount == 1)

        photosAPI.release()
        await first.value
        #expect(photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 158)])

        // 대조군: 응답 뒤 다시 저장 → 합 2번
        await harness.model.changePageNumber(photoId: "ph_1", text: "200")
        #expect(
            photosAPI.calls == [
                PageDeletePageCall(photoId: "ph_1", page: 158),
                PageDeletePageCall(photoId: "ph_1", page: 200),
            ])
    }

    /// `changePageNumber`가 `count`번 가짜에 닿을 때까지 기다린다.
    private static func waitForCalls(_ photosAPI: PageDeleteFakePhotosAPI, _ count: Int) async {
        var tries = 0
        while photosAPI.callCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
