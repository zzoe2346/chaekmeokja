import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 찍을 때 고른 문장이 되짚어 보기에서 이미 골라져 보이는지, 사진 줄 체크와 "사진 N장 중 찍을 때 고른 사진 M장".
@MainActor
@Suite
struct ReviewCapturePickTests {
    private static func photos() -> [ReviewPhoto] {
        [
            PickFixtures.ready("ph_1", shotOrder: 1),
            PickFixtures.ready("ph_2", shotOrder: 2),
            ReviewFixtures.photo(
                "ph_3", shotOrder: 3, status: .ready, marked: [ReviewFixtures.marked(4, 4)],
                draft: ReviewFixtures.draft(selections: [PickFixtures.range(4, 4)])),
        ]
    }

    @Test(
        "PICK-02 V1 찍을 때 ph_1에 [3-3], ph_3에 [1-1]을 남김(ph_3은 서버 draft [4-4]) → ph_1은 3-3만, ph_2는 표시 1-2, ph_3은 draft 4-4가 골라짐. 사진 줄 체크는 ph_1, ph_3. 문구 \"사진 3장 중 찍을 때 고른 사진 2장\". ph_1을 떠나면 [3-3] 저장. 대조군: 남긴 것 없음 → 문구 없음, 체크 없음, 표시 그대로"
    )
    func picksPreselectReview() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        await upload.queue.saveCapturePick(sessionId: "se_1", photoId: "ph_1", ranges: [PickFixtures.range(3, 3)])
        await upload.queue.saveCapturePick(sessionId: "se_1", photoId: "ph_3", ranges: [PickFixtures.range(1, 1)])
        // 다른 세션의 고르기는 보지 않는다
        await upload.queue.saveCapturePick(sessionId: "se_9", photoId: "ph_2", ranges: [PickFixtures.range(3, 3)])
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", Self.photos())), upload: upload)

        await harness.model.onAppear()

        #expect(harness.model.current?.photoId == "ph_1")
        #expect(harness.model.selection(photoId: "ph_1")?.ranges == [PickFixtures.range(3, 3)])
        #expect(harness.model.selection(photoId: "ph_2")?.ranges == [PickFixtures.range(1, 2)])
        #expect(harness.model.selection(photoId: "ph_3")?.ranges == [PickFixtures.range(4, 4)])
        #expect(harness.model.rows.filter(\.isSelected).map(\.range) == [PickFixtures.range(3, 3)])
        #expect(harness.model.stripCells.map(\.pickedAtCapture) == [true, false, true])
        #expect(harness.model.capturePickSummary == "사진 3장 중 찍을 때 고른 사진 2장")

        await harness.model.next()

        #expect(
            harness.saveAPI.saveCalls == [
                FakeReviewSaveAPI.SaveCall(
                    sessionId: "se_1", photoId: "ph_1",
                    draft: ReviewDraftRequest(selections: [PickFixtures.range(3, 3)], manualTexts: [], skipped: false))
            ])

        // 대조군: 남긴 것 없음
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", Self.photos())),
            upload: UploadQueueHarness(directory: emptyDirectory))
        await empty.model.onAppear()
        #expect(empty.model.selection(photoId: "ph_1")?.ranges == [PickFixtures.range(1, 2)])
        #expect(empty.model.stripCells.map(\.pickedAtCapture) == [false, false, false])
        #expect(empty.model.capturePickSummary == nil)
    }
}
