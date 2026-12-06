import APIClient
import Foundation

@testable import Chaekmeokja

/// 찍은 직후 문장 고르기 테스트가 쓰는 가짜와 도우미.

enum PickFixtures {
    static let sessionId = UploadQueueFixtures.sessionId

    static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    /// 찍는 동안의 조회 응답. 세션은 아직 열려 있다(`open`).
    static func fresh(_ photos: [ReviewPhoto], pollAfterMs: Int?) -> Result<ReviewFetch, APIError> {
        var review = ReviewFixtures.review(photos, pollAfterMs: pollAfterMs)
        review.status = "open"
        return .success(.fresh(review, etag: ReviewFixtures.etag))
    }

    /// 다 읽은 사진. 표시 [1,2], 추천 [3].
    static func ready(_ photoId: String, shotOrder: Int) -> ReviewPhoto {
        ReviewFixtures.photo(
            photoId, shotOrder: shotOrder, status: .ready, marked: [ReviewFixtures.marked(1, 2)],
            recommended: [ReviewFixtures.recommended(3)])
    }

    static func analyzing(_ photoId: String, shotOrder: Int) -> ReviewPhoto {
        ReviewFixtures.photo(photoId, shotOrder: shotOrder, status: .processing)
    }

    static func unreadable(_ photoId: String, shotOrder: Int, status: ReviewPhotoStatus = .lowOcr) -> ReviewPhoto {
        ReviewFixtures.photo(photoId, shotOrder: shotOrder, status: status)
    }
}

/// 고르기를 쓸 수 있는 `CaptureModel` 하나와 그 가짜. 큐는 임시 폴더에 둔다.
@MainActor
struct PickHarness {
    let model: CaptureModel
    let recorder: CaptureRecorder
    let clock: CleanupClock
    let upload: UploadQueueHarness
    let reviewAPI: FakeReviewAPI

    /// `withPick`이 거짓이면 고르기 없이 만든다(지금까지의 촬영).
    init(
        directory: UploadQueueDirectory,
        reviewAPI: FakeReviewAPI = FakeReviewAPI(),
        sentencesAPI: any ReviewSentencesAPI = NoReviewSentencesAPI(),
        recommendAPI: any ReviewRecommendAPI = NoReviewRecommendAPI(),
        mode: CaptureMode = .normal,
        scores: [Double] = [0.8],
        photoCount: Int = 0,
        withPick: Bool = true
    ) {
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let upload = UploadQueueHarness(directory: directory)
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let count = ConfirmPhotoCount(photoCount, growsOnConfirm: true)
        self.clock = clock
        self.recorder = recorder
        self.upload = upload
        self.reviewAPI = reviewAPI
        let services = CapturePickServices(
            reviewAPI: reviewAPI,
            sentencesAPI: sentencesAPI,
            recommendAPI: recommendAPI,
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            store: upload.queue
        )
        self.model = CaptureModel(
            sessionId: PickFixtures.sessionId,
            mode: mode,
            camera: FakeCameraAccess(.authorized),
            processor: ScriptedPhotoProcessor(scores: scores),
            photoLibrary: CountingPhotoLibrary(),
            uploadQueue: upload.queue,
            config: { CaptureFixtures.config() },
            photoCount: { count.value },
            now: { clock.now },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            onConfirmed: {
                recorder.confirmed()
                count.confirmed()
            },
            onClose: { recorder.close() },
            onEndReading: { recorder.endReading() },
            pickServices: withPick ? services : nil
        )
    }

    /// 화면을 열고 셔터를 한 번 누른다.
    func openAndShoot() async {
        await model.onAppear()
        await model.shutter(CaptureFixtures.raw)
    }

    /// 큐의 맨 끝 사진을 등록(`photoId`)하고 PUT과 완료 통보까지 끝낸다.
    func finishUpload(photoId: String, number: Int = 1) async throws -> PhotoMeta {
        upload.api.scriptRegister(.success(UploadQueueFixtures.registration(photoId: photoId, number: number)))
        await upload.queue.trigger()
        let items = await upload.queue.items()
        guard let meta = items.last else { throw CocoaError(.fileNoSuchFile) }
        await upload.finishUpload(key: meta.key, succeeded: true)
        return meta
    }

    /// 고르기 시트를 열고, 사진을 올리고, 결과를 한 번 받는다.
    func openPickAndUpload(photoId: String = "ph_1") async throws {
        await openAndShoot()
        await model.pickSentences()
        _ = try await finishUpload(photoId: photoId)
        await model.pick?.poll()
    }
}
