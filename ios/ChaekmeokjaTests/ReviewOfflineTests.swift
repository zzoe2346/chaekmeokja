import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기(S08) 첫 불러오기의 연결 실패를 다른 실패와 같은 오류 상태(LoadFailedState)로 보이는지 본다(SEO-234).
@MainActor
@Suite
struct ReviewOfflineTests {
    @Test(
        "SEO-234 V5 첫 불러오기 연결 실패 → .offline, loadMessage \"되짚어 볼 문장을 불러오지 못했어요\", loadDetail \"인터넷에 연결되어 있지 않아요\", retry()에 200 → .loaded, 두 값 nil. 대조군: 500 → .failed, loadDetail \"잠시 뒤에 다시 해 주세요\""
    )
    func offlineShowsLoadFailedWithDetail() async throws {
        let offlineAPI = FakeReviewAPI(.failure(ReviewFixtures.offline))
        let offline = ReviewHarness(reviewAPI: offlineAPI)

        await offline.model.onAppear()

        #expect(offline.model.loadState == .offline)
        #expect(offline.model.loadMessage == "되짚어 볼 문장을 불러오지 못했어요")
        #expect(offline.model.loadDetail == "인터넷에 연결되어 있지 않아요")
        #expect(offline.model.photos.isEmpty)

        offlineAPI.script(
            ReviewFixtures.fresh(
                [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                pollAfterMs: nil
            ))
        await offline.model.retry()

        #expect(offlineAPI.callCount == 2)
        #expect(offline.model.loadState == .loaded)
        #expect(offline.model.loadMessage == nil)
        #expect(offline.model.loadDetail == nil)
        #expect(offline.model.photos.map(\.photoId) == ["ph_1"])

        // 대조군: 서버 오류
        let failing = ReviewHarness(reviewAPI: FakeReviewAPI(.failure(ReviewFixtures.serverError)))

        await failing.model.onAppear()

        #expect(failing.model.loadState == .failed)
        #expect(failing.model.loadMessage == "되짚어 볼 문장을 불러오지 못했어요")
        #expect(failing.model.loadDetail == "잠시 뒤에 다시 해 주세요")
    }

    @Test(
        "SEO-234 V6 카탈로그에 review.loadOffline 키와 \"연결되면 되짚어 볼 수 있어요\" 값 0개, ReviewView의 .offline 갈래에 LoadFailedState( 1번과 \"wifi.slash\", DSEmptyState( 0번. 대조군: .failed 갈래에 LoadFailedState( 1번, review.loadFailed 값 그대로"
    )
    func offlineBranchUsesLoadFailedState() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["review.loadOffline"] == nil)
        #expect(try MovedCopy.catalogKeys(containing: "연결되면 되짚어 볼 수 있어요").isEmpty)

        // 대조군
        #expect(catalog.koValues["review.loadFailed"] == ["되짚어 볼 문장을 불러오지 못했어요"])
    }
}
