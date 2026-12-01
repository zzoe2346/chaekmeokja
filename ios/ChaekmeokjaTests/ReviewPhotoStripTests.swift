import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기 맨 위 사진 띠(SEO-229): 칸마다 상태, 올리는 중 칸, 누르면 그 사진으로.
@MainActor
@Suite
struct ReviewPhotoStripTests {
    @Test(
        "SEO-229 V1 사진 ready·low_ocr·failed·queued·processing과 이 세션 큐에 안 올라간 2장 → 띠 7칸(다 읽음, 못 읽음 2, 읽는 중 2, 올리는 중 2), 번호 1~7, 올리는 중 칸은 못 누름, 지금 사진만 1번째. 대조군: 올라간 큐 사진과 다른 세션 큐 사진은 칸 없음"
    )
    func stripShowsStatusPerPhotoAndUploadsAtEnd() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        // 대조군 준비: 이 세션의 이미 올라간 사진(ph_5)과 다른 세션의 안 올라간 사진
        let uploaded = try await ReviewQueueSeed.photo(
            upload, sessionId: ReviewFixtures.sessionId, shotOrder: 5, photoId: "ph_5", finish: true)
        try #require(await upload.item(uploaded.key)?.state == .uploaded)
        try await upload.queue.enqueue(
            sessionId: "se_other", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        // 이 세션의 안 올라간 사진 2장(찍기만 함)
        try await upload.queue.enqueue(
            sessionId: ReviewFixtures.sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: 6, blurScore: 0.8)
        try await upload.queue.enqueue(
            sessionId: ReviewFixtures.sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: 7, blurScore: 0.8)
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo("ph_3", shotOrder: 3, status: .failed),
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo("ph_5", shotOrder: 5, status: .processing),
                        ReviewFixtures.photo("ph_2", shotOrder: 2, status: .lowOcr),
                        ReviewFixtures.photo("ph_4", shotOrder: 4, status: .queued),
                    ],
                    pollAfterMs: 2000
                )),
            upload: upload
        )

        await harness.model.onAppear()

        try #require(harness.model.current?.photoId == "ph_1")
        let cells = harness.model.stripCells
        #expect(cells.count == 7)
        #expect(Set(cells.map(\.id)).count == 7)
        #expect(Array(cells.prefix(5)).map(\.id) == ["ph_1", "ph_2", "ph_3", "ph_4", "ph_5"])
        #expect(cells.map(\.order) == [1, 2, 3, 4, 5, 6, 7])
        #expect(cells.map(\.photoId) == ["ph_1", "ph_2", "ph_3", "ph_4", "ph_5", nil, nil])
        #expect(
            cells.map(\.status) == [.done, .unreadable, .unreadable, .reading, .reading, .uploading, .uploading])
        #expect(cells.map(\.isSelectable) == [true, true, true, true, true, false, false])
        #expect(cells.map(\.isCurrent) == [true, false, false, false, false, false, false])
        #expect(
            cells.map(\.accessibilityLabel) == [
                "1번째 사진, 다 읽음",
                "2번째 사진, 못 읽음",
                "3번째 사진, 못 읽음",
                "4번째 사진, 읽는 중",
                "5번째 사진, 읽는 중",
                "6번째 사진, 올리는 중",
                "7번째 사진, 올리는 중",
            ])
    }

    @Test(
        "SEO-229 V2 low_ocr ph_2를 다시 찍어 올리는 중, 다른 사진 1장도 올리는 중 → 2번째 칸이 그 자리에서 \"2번째 사진, 올리는 중\"이고 누를 수 있음, 끝 올리는 중 칸은 1개. 누르면 ph_2로 감"
    )
    func replacingPhotoUploadsInPlace() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        try await upload.queue.enqueue(
            sessionId: ReviewFixtures.sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8,
            replacesPhotoId: "ph_2")
        try await upload.queue.enqueue(
            sessionId: ReviewFixtures.sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: 4, blurScore: 0.8)
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo("ph_2", shotOrder: 2, status: .lowOcr),
                        ReviewFixtures.photo(
                            "ph_3", shotOrder: 3, status: .ready, marked: [ReviewFixtures.marked(2, 2)]),
                    ],
                    pollAfterMs: nil
                )),
            upload: upload
        )

        await harness.model.onAppear()

        try #require(harness.model.isReplacing(photoId: "ph_2"))
        try #require(harness.model.current?.photoId == "ph_1")
        let cells = harness.model.stripCells
        #expect(cells.count == 4)
        #expect(cells.map(\.photoId) == ["ph_1", "ph_2", "ph_3", nil])
        #expect(cells.map(\.status) == [.done, .uploading, .done, .uploading])
        #expect(cells.map(\.isSelectable) == [true, true, true, false])
        #expect(cells.map(\.accessibilityLabel)[1] == "2번째 사진, 올리는 중")
        #expect(cells.map(\.accessibilityLabel)[3] == "4번째 사진, 올리는 중")

        await harness.model.select(photoId: "ph_2")

        #expect(harness.model.current?.photoId == "ph_2")
        #expect(harness.model.index == 1)
        #expect(harness.model.stripCells.map(\.isCurrent) == [false, true, false, false])
    }

    @Test(
        "SEO-229 V3 ph_1에서 고르기를 바꾸고 3번째 칸 누름 → ph_1 저장 1번 뒤 ph_3, 그 칸이 지금 사진. 다음 사진 → 안 본 ph_2. 대조군: 저장 500이면 ph_1에 머묾"
    )
    func selectingCellSavesThenMoves() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewSaveAPI()
        saveAPI.scriptSave(.failure(ReviewFixtures.serverError))
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(
                    sessionId: ReviewFixtures.sessionId,
                    [
                        ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1),
                        ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
                        ReviewSaveFixtures.readyPhoto("ph_3", shotOrder: 3),
                    ])),
            saveAPI: saveAPI,
            upload: UploadQueueHarness(directory: directory)
        )
        let model = harness.model
        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        model.toggle(ReviewSaveFixtures.range(7, 7))

        // 대조군: 저장 500 → 머묾
        await model.select(photoId: "ph_3")

        #expect(saveAPI.saveCalls.map(\.photoId) == ["ph_1"])
        #expect(model.index == 0)
        #expect(model.current?.photoId == "ph_1")
        #expect(model.stripCells.map(\.isCurrent) == [true, false, false])

        // 저장 성공 → ph_3
        await model.select(photoId: "ph_3")

        #expect(saveAPI.saveCalls.map(\.photoId) == ["ph_1", "ph_1"])
        #expect(saveAPI.saveCalls.last?.draft.selections == [ReviewSaveFixtures.range(3, 4)])
        #expect(model.index == 2)
        #expect(model.current?.photoId == "ph_3")
        #expect(model.stripCells.map(\.isCurrent) == [false, false, true])

        // 본 사진은 ph_1, ph_3. 다음 사진은 안 본 ph_2
        #expect(model.nextButtonText == "다음 사진")
        await model.next()

        #expect(model.current?.photoId == "ph_2")
        #expect(harness.routes.routes.isEmpty)
        #expect(saveAPI.completeCalls.isEmpty)
    }
}
