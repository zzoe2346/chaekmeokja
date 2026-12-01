import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 못 읽은 사진의 아래 막대(다시 찍기, 직접 입력하기, 건너뛰기)를 보일 때(SEO-229).
@MainActor
@Suite
struct ReviewUnreadableBarTests {
    @Test(
        "SEO-229 V6 low_ocr 사진 → 못 읽음 막대, 직접 입력하면 평소 막대(다음 사진). ready 사진 → 평소 막대. failed 사진 → 못 읽음 막대, 건너뛰면 평소 막대(마치기)"
    )
    func unreadableBarUntilTypedOrSkipped() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewSaveAPI()
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(
                    sessionId: ReviewFixtures.sessionId,
                    [
                        ReviewFixtures.photo("ph_1", shotOrder: 1, status: .lowOcr),
                        ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
                        ReviewFixtures.photo("ph_3", shotOrder: 3, status: .failed),
                    ])),
            saveAPI: saveAPI,
            upload: UploadQueueHarness(directory: directory),
            config: ReviewSaveFixtures.manualConfig
        )
        let model = harness.model

        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        #expect(model.showsUnreadableBar)

        model.addManualText("직접 쓴 문장")

        try #require(model.selection(photoId: "ph_1")?.manualTexts == ["직접 쓴 문장"])
        #expect(model.showsUnreadableBar == false)
        #expect(model.nextButtonText == "다음 사진")

        await model.next()

        #expect(saveAPI.saveCalls.map(\.photoId) == ["ph_1"])
        #expect(model.current?.photoId == "ph_2")
        #expect(model.showsUnreadableBar == false)

        await model.next()

        #expect(model.current?.photoId == "ph_3")
        #expect(model.showsUnreadableBar)

        await model.skip()

        #expect(saveAPI.saveCalls.map(\.photoId) == ["ph_1", "ph_3"])
        #expect(saveAPI.saveCalls.last?.draft.skipped == true)
        #expect(model.current?.photoId == "ph_3")
        #expect(model.showsUnreadableBar == false)
        #expect(model.nextButtonText == "마치기")
    }
}
