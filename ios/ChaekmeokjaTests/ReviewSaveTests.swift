import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewSaveTests {
    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewSaveFixtures.range(start, end)
    }

    @Test(
        "REV-13 V55 선택을 바꾸고 다음 → PUT …/review/photos/{photoId} 본문 selections·manualTexts·skipped false. 대조군: 바꾸지 않고 다음 → PUT 0번"
    )
    func nextSavesOnlyChangedPhoto() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(
                    sessionId: "se_1",
                    [
                        ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1),
                        ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
                        ReviewSaveFixtures.readyPhoto("ph_3", shotOrder: 3),
                    ])),
            upload: UploadQueueHarness(directory: directory),
            config: ReviewSaveFixtures.manualConfig
        )
        let model = harness.model

        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4), Self.range(7, 7)])

        // 선택을 바꿈: [7,7]을 빼고 직접 입력 하나
        model.toggle(Self.range(7, 7))
        model.addManualText("직접 입력 글 55")
        await model.next()

        #expect(harness.saveAPI.saveCalls.count == 1)
        let call = try #require(harness.saveAPI.saveCalls.first)
        #expect(call.sessionId == "se_1")
        #expect(call.photoId == "ph_1")
        #expect(
            call.draft
                == ReviewDraftRequest(
                    selections: [Self.range(3, 4)], manualTexts: ["직접 입력 글 55"], skipped: false))
        #expect(call.draft.skipped == false)
        #expect(model.current?.photoId == "ph_2")

        // 대조군: 바꾸지 않고 다음
        await model.next()

        #expect(harness.saveAPI.saveCalls.count == 1)
        #expect(model.current?.photoId == "ph_3")
        #expect(harness.saveAPI.completeCalls.isEmpty)
    }

    @Test("REV-08 V56 low_ocr 사진에서 건너뛰기 → PUT 본문 skipped true, selections [], 다음 사진으로")
    func skipSavesSkippedAndMovesOn() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(
                    sessionId: "se_1",
                    [
                        ReviewFixtures.photo("ph_1", shotOrder: 1, status: .lowOcr),
                        ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
                    ])),
            upload: UploadQueueHarness(directory: directory)
        )
        let model = harness.model

        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        try #require(model.current?.status == .lowOcr)

        await model.skip()

        #expect(harness.saveAPI.saveCalls.count == 1)
        let call = try #require(harness.saveAPI.saveCalls.first)
        #expect(call.photoId == "ph_1")
        #expect(call.draft.skipped == true)
        #expect(call.draft.selections == [])
        #expect(model.current?.photoId == "ph_2")
        #expect(harness.saveAPI.completeCalls.isEmpty)
    }

    @Test(
        "REV-13 V57 PUT 연결 실패 → 같은 사진에 머묾, 문구 \"저장하지 못했어요. 다시 해 주세요\". 닫기에서 실패 → 저장하지 않고 닫기를 고르면 세션 화면 닫힘 / PUT 409 SESSION_CLOSED → 세션 화면 닫힘"
    )
    func saveFailureKeepsPhotoAndOffersCloseWithoutSaving() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let photos = [
            ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1),
            ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
        ]
        let saveAPI = FakeReviewSaveAPI()
        saveAPI.scriptSave(.failure(ReviewSaveFixtures.offline), .failure(ReviewSaveFixtures.offline))
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", photos)),
            saveAPI: saveAPI,
            upload: UploadQueueHarness(directory: directory)
        )
        let model = harness.model

        await model.onAppear()
        model.toggle(Self.range(7, 7))

        // 다음에서 연결 실패
        await model.next()

        #expect(saveAPI.saveCalls.count == 1)
        #expect(model.current?.photoId == "ph_1")
        #expect(model.message == "저장하지 못했어요. 다시 해 주세요")
        #expect(model.showsCloseWithoutSaving == false)
        #expect(harness.closes.count == 0)

        // 닫기에서 실패 → 머물고 "저장하지 않고 닫기"
        await model.closeReview()

        #expect(saveAPI.saveCalls.count == 2)
        #expect(harness.closes.count == 0)
        #expect(model.current?.photoId == "ph_1")
        #expect(model.message == "저장하지 못했어요. 다시 해 주세요")
        #expect(model.showsCloseWithoutSaving == true)

        model.closeWithoutSaving()

        #expect(harness.closes.count == 1)
        #expect(saveAPI.saveCalls.count == 2)

        // PUT 409 SESSION_CLOSED → 세션 화면 닫힘
        let closedDirectory = UploadQueueDirectory()
        defer { closedDirectory.tearDown() }
        let closedSave = FakeReviewSaveAPI()
        closedSave.scriptSave(.failure(ReviewSaveFixtures.sessionClosed))
        let closed = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", photos)),
            saveAPI: closedSave,
            upload: UploadQueueHarness(directory: closedDirectory)
        )

        await closed.model.onAppear()
        closed.model.toggle(Self.range(7, 7))
        try #require(closed.closes.count == 0)
        await closed.model.next()

        #expect(closedSave.saveCalls.count == 1)
        #expect(closed.closes.count == 1)
        #expect(closed.routes.routes.isEmpty)
    }

    @Test(
        "REV-13 V75 PUT 409 REVIEW_NOT_READY / 409 INVALID_STATE / 422 → GET …/review 1번 더, 같은 사진에 머묾. 대조군: 200 → 다음 사진, GET 더 부르지 않음"
    )
    func rejectedSaveReloadsReview() async throws {
        let photos = [
            ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1),
            ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
        ]
        let rejections = [
            ReviewSaveFixtures.reviewNotReady,
            ReviewSaveFixtures.invalidState,
            ReviewSaveFixtures.invalidSelection,
        ]
        for rejection in rejections {
            let directory = UploadQueueDirectory()
            defer { directory.tearDown() }
            let saveAPI = FakeReviewSaveAPI()
            saveAPI.scriptSave(.failure(rejection))
            let harness = ReviewSaveHarness(
                reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", photos)),
                saveAPI: saveAPI,
                upload: UploadQueueHarness(directory: directory)
            )
            let model = harness.model

            await model.onAppear()
            try #require(harness.reviewAPI.callCount == 1)
            model.toggle(Self.range(7, 7))
            await model.next()

            #expect(saveAPI.saveCalls.count == 1, "\(rejection)")
            #expect(harness.reviewAPI.callCount == 2, "\(rejection)")
            #expect(model.current?.photoId == "ph_1", "\(rejection)")
            #expect(harness.closes.count == 0, "\(rejection)")
        }

        // 대조군: 200
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", photos)),
            upload: UploadQueueHarness(directory: directory)
        )

        await harness.model.onAppear()
        harness.model.toggle(Self.range(7, 7))
        await harness.model.next()

        #expect(harness.saveAPI.saveCalls.count == 1)
        #expect(harness.reviewAPI.callCount == 1)
        #expect(harness.model.current?.photoId == "ph_2")
    }

    @Test("REV-13 V76 선택을 바꾸고 닫기 → PUT 1번(바꾼 selections) 뒤 세션 화면 닫힘. 대조군: 바꾸지 않고 닫기 → PUT 0번, 닫힘")
    func closeSavesChangedSelection() async throws {
        let photos = [
            ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1),
            ReviewSaveFixtures.readyPhoto("ph_2", shotOrder: 2),
        ]
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", photos)),
            upload: UploadQueueHarness(directory: directory)
        )

        await harness.model.onAppear()
        harness.model.toggle(Self.range(3, 4))
        await harness.model.closeReview()

        #expect(harness.saveAPI.saveCalls.count == 1)
        let call = try #require(harness.saveAPI.saveCalls.first)
        #expect(call.photoId == "ph_1")
        #expect(call.draft.selections == [Self.range(7, 7)])
        #expect(call.draft.skipped == false)
        #expect(harness.closes.count == 1)
        #expect(harness.routes.routes.isEmpty)

        // 대조군: 바꾸지 않고 닫기
        let unchangedDirectory = UploadQueueDirectory()
        defer { unchangedDirectory.tearDown() }
        let unchanged = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", photos)),
            upload: UploadQueueHarness(directory: unchangedDirectory)
        )

        await unchanged.model.onAppear()
        await unchanged.model.closeReview()

        #expect(unchanged.saveAPI.saveCalls.isEmpty)
        #expect(unchanged.closes.count == 1)
    }
}
