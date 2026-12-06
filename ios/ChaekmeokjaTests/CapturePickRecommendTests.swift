import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 찍은 직후 고르기 시트의 AI 추천 받기. 세션이 아직 열려 있어도(`open`) 되짚어 보기와 같은 버튼을 쓴다.
@MainActor
@Suite
struct CapturePickRecommendTests {
    private static func photo(_ recommendation: ReviewRecommendation) -> ReviewPhoto {
        var photo = ReviewFixtures.photo(
            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 2)])
        photo.recommendation = recommendation
        return photo
    }

    @Test(
        "PICK-04 열린 세션, 추천 none인 사진의 고르기 → 추천 자리 button, 누름 → POST se_1 ph_1 한 번, 고르는 중(pending). 대조군: 추천 unavailable → hidden, 눌러도 POST 없음"
    )
    func recommendButtonWorksWhileReading() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let recommendAPI = FakeReviewRecommendAPI(.success(.pending))
        let harness = PickHarness(
            directory: directory,
            reviewAPI: FakeReviewAPI(PickFixtures.fresh([Self.photo(.none)], pollAfterMs: nil)),
            recommendAPI: recommendAPI)
        try await harness.openPickAndUpload()
        let pick = try #require(harness.model.pick)

        #expect(pick.phase == .picking)
        #expect(pick.recommendSlot == .button)

        await pick.requestRecommendation()

        #expect(recommendAPI.calls == ["se_1 ph_1"])
        #expect(pick.recommendSlot == .pending)

        // 대조군: 추천을 받을 수 없는 사진
        let otherDirectory = UploadQueueDirectory()
        defer { otherDirectory.tearDown() }
        let blockedAPI = FakeReviewRecommendAPI()
        let blocked = PickHarness(
            directory: otherDirectory,
            reviewAPI: FakeReviewAPI(PickFixtures.fresh([Self.photo(.unavailable)], pollAfterMs: nil)),
            recommendAPI: blockedAPI)
        try await blocked.openPickAndUpload()
        let blockedPick = try #require(blocked.model.pick)

        #expect(blockedPick.recommendSlot == .hidden)
        await blockedPick.requestRecommendation()
        #expect(blockedAPI.calls.isEmpty)
    }
}
