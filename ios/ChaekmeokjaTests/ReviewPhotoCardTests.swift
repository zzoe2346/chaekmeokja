import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewPhotoCardTests {
    @Test(
        "CAP-06 V62 사진 카드 → 쪽수 고치기 \"158\" → PATCH /photos/{id} 본문 pageNumber 158, 카드 \"158쪽\" / 비움 → pageNumber null. 대조군: \"0\", \"10000\" → 저장 꺼짐"
    )
    func changesPageNumber() async throws {
        let photosAPI = PageDeleteFakePhotosAPI(results: [.success(158), .success(nil)])
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                    pollAfterMs: nil
                )),
            photosAPI: photosAPI
        )
        await harness.model.onAppear()
        try #require(harness.model.pageText(photoId: "ph_1") == "쪽수 넣기")

        #expect(ReviewModel.isValidPageNumber("158") == true)
        await harness.model.changePageNumber(photoId: "ph_1", text: "158")

        #expect(photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 158)])
        #expect(harness.model.pageText(photoId: "ph_1") == "158쪽")

        // 비움 → null
        #expect(ReviewModel.isValidPageNumber("") == true)
        await harness.model.changePageNumber(photoId: "ph_1", text: "")

        #expect(
            photosAPI.calls == [
                PageDeletePageCall(photoId: "ph_1", page: 158),
                PageDeletePageCall(photoId: "ph_1", page: nil),
            ])
        #expect(harness.model.pageText(photoId: "ph_1") == "쪽수 넣기")

        // 대조군: 범위 밖 → 저장 꺼짐
        #expect(ReviewModel.isValidPageNumber("0") == false)
        #expect(ReviewModel.isValidPageNumber("10000") == false)
    }

    @Test("REV-07 V63 원본 보기: 기기 캐시에 그 photoId 있음 → GET /photos/{id}/image 0번 / 없음 → 1번")
    func originalPrefersDeviceCopy() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let meta = try await ReviewQueueSeed.photo(
            upload, sessionId: ReviewFixtures.sessionId, shotOrder: 1, photoId: "ph_local", finish: true)
        try #require(await upload.item(meta.key)?.state == .uploaded)
        try #require(await upload.queue.localImage(photoId: "ph_local") != nil)

        let remoteURL = PhotoFixtures.signedURL("ph_remote")
        let remoteBytes = PhotoFixtures.imageBytes()
        let photosAPI = FakePhotosAPI(.success(PhotoFixtures.fresh(remoteURL)))
        let fetcher = PhotoRecordingFetcher(.success(remoteBytes))
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_local", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo(
                            "ph_remote", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ],
                    pollAfterMs: nil
                )),
            photosAPI: photosAPI,
            fetcher: fetcher,
            upload: upload
        )
        await harness.model.onAppear()

        let local = await harness.model.originalImage(photoId: "ph_local")

        #expect(local == UploadQueueFixtures.jpeg)
        #expect(photosAPI.callCount == 0)
        #expect(fetcher.urls.isEmpty)

        // 대조군: 기기에 없음 → GET /photos/{id}/image 1번
        let remote = await harness.model.originalImage(photoId: "ph_remote")

        #expect(remote == remoteBytes)
        #expect(photosAPI.photoIds == ["ph_remote"])
        #expect(fetcher.urls == [remoteURL])
    }
}
