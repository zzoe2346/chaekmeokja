import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 되짚어 보기(S08) 불러오기 테스트가 쓰는 가짜와 도우미.

/// `review(sessionId:ifNoneMatch:)` 한 번의 입력.
struct ReviewLoadCall: Sendable, Equatable {
    let sessionId: String
    let ifNoneMatch: String?
}

/// `GET /sessions/{id}/review` 가짜.
///
/// 넣은 결과를 차례로 돌려준다. 다 쓰면 마지막에 돌려준 것을 계속 돌려준다(처음부터 비었으면 500).
/// `script(_:)`로 뒤에 더하면 다음 호출부터 그것을 쓴다.
final class FakeReviewAPI: ReviewAPI, Sendable {
    private struct State {
        var results: [Result<ReviewFetch, APIError>]
        var last: Result<ReviewFetch, APIError>?
        var calls: [ReviewLoadCall] = []
    }

    private static let missing = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")

    private let state: Mutex<State>

    init(_ results: Result<ReviewFetch, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [ReviewLoadCall] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 결과를 뒤에 더한다.
    func script(_ results: Result<ReviewFetch, APIError>...) {
        state.withLock { $0.results.append(contentsOf: results) }
    }

    func review(sessionId: String, ifNoneMatch: String?) async throws -> ReviewFetch {
        let result = state.withLock { state -> Result<ReviewFetch, APIError> in
            state.calls.append(ReviewLoadCall(sessionId: sessionId, ifNoneMatch: ifNoneMatch))
            if !state.results.isEmpty {
                state.last = state.results.removeFirst()
            }
            return state.last ?? .failure(Self.missing)
        }
        return try result.get()
    }
}

/// `onClose`가 불린 수.
@MainActor
final class ReviewCloseRecorder {
    private(set) var count = 0

    func close() {
        count += 1
    }
}

enum ReviewFixtures {
    static let sessionId = UploadQueueFixtures.sessionId
    static let start = ReadingFixtures.date("2026-11-09T10:00:00Z")
    static let etag = #""e1""#
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")

    /// `start`에서 초만큼 지난 시각.
    static func after(seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    static func marked(_ start: Int, _ end: Int) -> ReviewMarked {
        ReviewMarked(start: start, end: end, text: "표시한 문장 \(start)-\(end)", markType: "highlighter")
    }

    static func recommended(_ index: Int) -> ReviewRecommended {
        ReviewRecommended(start: index, end: index, text: "추천 문장 \(index)")
    }

    static func draft(selections: [ReviewRange]) -> ReviewDraft {
        ReviewDraft(selections: selections, manualTexts: [], skipped: false, updatedAt: start)
    }

    /// 사진 한 장. `ready`가 아니면 문장 칸은 빈다(서버와 같음).
    static func photo(
        _ photoId: String,
        shotOrder: Int,
        status: ReviewPhotoStatus,
        pageNumber: Int? = nil,
        marked: [ReviewMarked] = [],
        recommended: [ReviewRecommended] = [],
        draft: ReviewDraft? = nil
    ) -> ReviewPhoto {
        let markedCount = marked.reduce(0) { $0 + ($1.end - $1.start + 1) }
        return ReviewPhoto(
            photoId: photoId,
            shotOrder: shotOrder,
            status: status,
            pageNumber: pageNumber,
            sentenceCount: status == .ready ? markedCount + recommended.count + 3 : 0,
            otherSentenceCount: status == .ready ? 3 : 0,
            marked: marked,
            recommended: recommended,
            draft: draft
        )
    }

    /// 서버 모양의 응답. `progress.total`은 사진 수, `ready`는 `ready`·`low_ocr`·`failed` 수(서버 spec).
    static func review(_ photos: [ReviewPhoto], pollAfterMs: Int?) -> SessionReview {
        let ready = photos.count { [ReviewPhotoStatus.ready, .lowOcr, .failed].contains($0.status) }
        return SessionReview(
            sessionId: sessionId,
            status: "reviewing",
            photos: photos,
            progress: ReviewProgress(ready: ready, total: photos.count),
            pollAfterMs: pollAfterMs
        )
    }

    static func fresh(_ photos: [ReviewPhoto], pollAfterMs: Int?, etag: String? = etag) -> Result<
        ReviewFetch, APIError
    > {
        .success(.fresh(review(photos, pollAfterMs: pollAfterMs), etag: etag))
    }
}

/// `ReviewModel` 하나와 그 가짜. 시계는 `ReviewFixtures.start`에서 시작한다.
/// 원본 받기는 `photosAPI`와 `fetcher`로 하고, 서명 주소 만료는 `MySentencesFixtures.now`로 잰다.
@MainActor
struct ReviewHarness {
    let model: ReviewModel
    let reviewAPI: FakeReviewAPI
    let clock: CleanupClock
    let closes: ReviewCloseRecorder
    let upload: UploadQueueHarness?

    init(
        reviewAPI: FakeReviewAPI,
        photosAPI: any PhotosAPI = NoPhotosAPI(),
        fetcher: any ImageDataFetching = PhotoRecordingFetcher(.failure(URLError(.badServerResponse))),
        upload: UploadQueueHarness? = nil,
        clock: CleanupClock = CleanupClock(ReviewFixtures.start)
    ) {
        let closes = ReviewCloseRecorder()
        let loaderNow = MySentencesFixtures.now
        self.reviewAPI = reviewAPI
        self.clock = clock
        self.closes = closes
        self.upload = upload
        self.model = ReviewModel(
            sessionId: ReviewFixtures.sessionId,
            reviewAPI: reviewAPI,
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: upload?.queue,
            now: { clock.now },
            onClose: { closes.close() }
        )
    }
}

enum ReviewQueueSeed {
    /// 그 세션 큐에 사진 한 장을 넣고 한 번 돌린다. 등록은 `photoId`를 주고, 돌고 나면 `put`이다.
    /// `finish`이면 PUT과 완료 통보까지 끝내 `uploaded`(원본 보기 캐시)로 둔다.
    static func photo(
        _ upload: UploadQueueHarness, sessionId: String, shotOrder: Int, photoId: String, finish: Bool = false
    ) async throws -> PhotoMeta {
        upload.api.scriptRegister(.success(UploadQueueFixtures.registration(photoId: photoId, number: shotOrder)))
        let meta = try await upload.queue.enqueue(
            sessionId: sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: shotOrder, blurScore: 0.8)
        await upload.queue.trigger()
        if finish {
            await upload.finishUpload(key: meta.key, succeeded: true)
        }
        return meta
    }
}
