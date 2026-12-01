import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 글자를 못 읽은 사진을 S08에서 다시 찍기(REV-08, P-CAP-04).
@MainActor
@Suite
struct ReviewRetakeTests {
    @Test(
        "P-CAP-04 V25 다시 찍기 모드, 사진 수 3, 한도 3 → 찍힘, 큐 항목 replacesPhotoId가 넘긴 ID, shotOrder가 넘긴 값. 확정 → S08로 돌아감. 대조군: 보통 모드는 같은 사진 수·한도에서 v2-PhotoLimit"
    )
    func retakeIgnoresPhotoLimit() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReviewRetakeHarness(
            directory: directory, config: CaptureFixtures.config(maxPhotosPerSession: 3))
        await harness.model.onAppear()
        harness.model.showNext()
        try #require(harness.model.current?.photoId == "ph_2")
        try #require(harness.model.photos.count == 3)

        harness.model.retake()

        let capture = try #require(harness.model.capture)
        #expect(capture.mode == .retake(replacesPhotoId: "ph_2", shotOrder: 2))
        await capture.onAppear()
        await capture.shutter(CaptureFixtures.raw)

        #expect(capture.showsPhotoLimit == false)
        #expect(capture.card == .thumbnail)

        await capture.close()

        let queued = await harness.upload.queue.items()
        #expect(queued.count == 1)
        #expect(queued.first?.sessionId == "se_1")
        #expect(queued.first?.replacesPhotoId == "ph_2")
        #expect(queued.first?.shotOrder == 2)
        #expect(harness.model.capture == nil)
        #expect(harness.closes.count == 0)
        #expect(harness.routes.routes.isEmpty)

        // 대조군: 보통 모드(S05), 사진 수 3, 한도 3 → 한도 카드, 큐 그대로
        let normalDirectory = UploadQueueDirectory()
        defer { normalDirectory.tearDown() }
        let normal = ReadingCaptureHarness(
            directory: normalDirectory, serverPhotoCount: 3,
            config: CaptureFixtures.config(maxPhotosPerSession: 3))
        await normal.model.onAppear()
        try #require(normal.model.photoCount == 3)
        normal.model.openCamera()
        let normalCapture = try #require(normal.model.capture)
        await normalCapture.onAppear()

        await normalCapture.shutter(CaptureFixtures.raw)

        #expect(normalCapture.showsPhotoLimit)
        #expect(normalCapture.card == nil)
        #expect(await normal.upload.queue.items().isEmpty)
    }

    @Test(
        "REV-08 V64 low_ocr 사진에서 다시 찍기 → S06 다시 찍기 모드(replacesPhotoId, 그 shotOrder), 확정 → S08 같은 자리에 기기 썸네일과 \"올리는 중\", 큐 1장. 대조군: 찍지 않고 닫기 → 큐 0장, 그 자리는 서버 사진 그대로"
    )
    func retakeLowOcrPhotoKeepsPlace() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReviewRetakeHarness(directory: directory, scores: [0.1])
        await harness.model.onAppear()
        harness.model.showNext()
        try #require(harness.model.current?.photoId == "ph_2")
        try #require(harness.model.current?.status == .lowOcr)
        #expect(harness.model.index == 1)
        #expect(harness.model.isReplacing(photoId: "ph_2") == false)
        #expect(harness.model.replacementImageURL(photoId: "ph_2") == nil)
        #expect(harness.model.stripCells.map(\.status) == [.done, .unreadable, .done])

        // 대조군: 다시 찍기를 열고 찍지 않고 닫기
        harness.model.retake()
        let abandoned = try #require(harness.model.capture)
        await abandoned.onAppear()
        await abandoned.close()

        #expect(harness.model.capture == nil)
        #expect(await harness.upload.queue.items().isEmpty)
        #expect(harness.model.index == 1)
        #expect(harness.model.isReplacing(photoId: "ph_2") == false)
        #expect(harness.model.stripCells.map(\.status) == [.done, .unreadable, .done])

        // 다시 찍기 → 흐림 카드 "그대로 쓰기"로 확정
        harness.model.retake()
        let capture = try #require(harness.model.capture)
        #expect(capture.mode == .retake(replacesPhotoId: "ph_2", shotOrder: 2))
        await capture.onAppear()
        await capture.shutter(CaptureFixtures.raw)
        try #require(capture.card == .blur)

        await capture.useAnyway()

        #expect(harness.model.capture == nil)
        #expect(harness.closes.count == 0)
        #expect(harness.routes.routes.isEmpty)
        #expect(harness.model.index == 1)
        #expect(harness.model.current?.photoId == "ph_2")
        #expect(harness.model.positionText == "2 / 3")
        #expect(harness.model.isReplacing(photoId: "ph_2"))
        #expect(harness.model.isReplacing(photoId: "ph_1") == false)
        #expect(harness.model.replacementImageURL(photoId: "ph_1") == nil)
        let imageURL = try #require(harness.model.replacementImageURL(photoId: "ph_2"))
        #expect(FileManager.default.contents(atPath: imageURL.path) == UploadQueueFixtures.jpeg)
        #expect(harness.model.stripCells.map(\.status) == [.done, .uploading, .done])

        let queued = await harness.upload.queue.items()
        #expect(queued.count == 1)
        #expect(queued.first?.replacesPhotoId == "ph_2")
        #expect(queued.first?.shotOrder == 2)
        #expect(await harness.upload.queue.pendingCount(sessionId: "se_1") == 1)
        #expect(harness.upload.api.registerCalls.isEmpty)
    }
}

/// 사진 3장(`ph_1` ready, `ph_2` low_ocr, `ph_3` ready)을 불러오는 `ReviewModel`과 그 가짜.
/// 카메라·전처리 가짜를 넘기고, 업로드 돌리기는 세기만 해서 큐는 `captured`에 머문다.
@MainActor
private struct ReviewRetakeHarness {
    let model: ReviewModel
    let upload: UploadQueueHarness
    let recorder: CaptureRecorder
    let closes: ReviewCloseRecorder
    let routes: ReviewRouteRecorder

    init(
        directory: UploadQueueDirectory,
        scores: [Double] = [0.8],
        config: AppConfig = CaptureFixtures.config()
    ) {
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh(
                [
                    ReviewFixtures.photo(
                        "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ReviewFixtures.photo("ph_2", shotOrder: 2, status: .lowOcr),
                    ReviewFixtures.photo(
                        "ph_3", shotOrder: 3, status: .ready, marked: [ReviewFixtures.marked(2, 2)]),
                ],
                pollAfterMs: nil
            ))
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let upload = UploadQueueHarness(directory: directory)
        let recorder = CaptureRecorder()
        let closes = ReviewCloseRecorder()
        let routes = ReviewRouteRecorder()
        self.upload = upload
        self.recorder = recorder
        self.closes = closes
        self.routes = routes
        self.model = ReviewModel(
            sessionId: ReviewFixtures.sessionId,
            reviewAPI: reviewAPI,
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: upload.queue,
            now: { clock.now },
            onClose: { closes.close() },
            sentencesAPI: NoReviewSentencesAPI(),
            config: { config },
            saveAPI: FakeReviewSaveAPI(),
            onRoute: { routes.route($0) },
            camera: FakeCameraAccess(.authorized),
            processor: ScriptedPhotoProcessor(scores: scores),
            photoLibrary: CountingPhotoLibrary(),
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() }
        )
    }
}
