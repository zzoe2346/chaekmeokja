import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 되짚어 보기(S08) 저장·마치기 테스트가 쓰는 가짜와 도우미.

/// `PUT …/review/photos/{photoId}`·`POST …/review/complete` 가짜.
///
/// - 저장: 넣은 결과를 차례로, 다 쓰면 성공(200).
/// - 마치기: 넣은 결과를 차례로, 다 쓰면 `next` `action`.
/// - `holdComplete(_:)`로 문을 걸면 마치기 호출을 기록한 뒤 문이 열릴 때까지 붙잡는다.
/// - 저장과 마치기를 부른 순서를 `events`에 남긴다("save:<photoId>", "complete:<sessionId>").
final class FakeReviewSaveAPI: ReviewSaveAPI, Sendable {
    struct SaveCall: Sendable, Equatable {
        let sessionId: String
        let photoId: String
        let draft: ReviewDraftRequest
    }

    struct CompleteCall: Sendable, Equatable {
        let sessionId: String
        let idempotencyKey: String
    }

    private struct State {
        var saveScript: [Result<Void, APIError>] = []
        var completeScript: [Result<ReviewNext, APIError>] = []
        var saveCalls: [SaveCall] = []
        var completeCalls: [CompleteCall] = []
        var events: [String] = []
        var completeGate: UploadGate?
    }

    private let state = Mutex(State())

    /// 저장 호출, 받은 순서대로.
    var saveCalls: [SaveCall] {
        state.withLock { $0.saveCalls }
    }

    /// 마치기 호출, 받은 순서대로.
    var completeCalls: [CompleteCall] {
        state.withLock { $0.completeCalls }
    }

    /// 저장과 마치기를 받은 순서.
    var events: [String] {
        state.withLock { $0.events }
    }

    /// 저장 결과를 차례로 쓰도록 뒤에 더한다.
    func scriptSave(_ results: Result<Void, APIError>...) {
        state.withLock { $0.saveScript.append(contentsOf: results) }
    }

    /// 마치기 결과를 차례로 쓰도록 뒤에 더한다.
    func scriptComplete(_ results: Result<ReviewNext, APIError>...) {
        state.withLock { $0.completeScript.append(contentsOf: results) }
    }

    /// 마치기 호출을 이 문에 붙잡는다.
    func holdComplete(_ gate: UploadGate) {
        state.withLock { $0.completeGate = gate }
    }

    func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {
        let result = state.withLock { state -> Result<Void, APIError> in
            state.saveCalls.append(SaveCall(sessionId: sessionId, photoId: photoId, draft: draft))
            state.events.append("save:\(photoId)")
            return state.saveScript.isEmpty ? .success(()) : state.saveScript.removeFirst()
        }
        try result.get()
    }

    func completeReview(sessionId: String, idempotencyKey: String) async throws -> ReviewNext {
        let (result, gate) = state.withLock { state -> (Result<ReviewNext, APIError>, UploadGate?) in
            state.completeCalls.append(CompleteCall(sessionId: sessionId, idempotencyKey: idempotencyKey))
            state.events.append("complete:\(sessionId)")
            let result: Result<ReviewNext, APIError> =
                state.completeScript.isEmpty ? .success(.action) : state.completeScript.removeFirst()
            return (result, state.completeGate)
        }
        if let gate {
            await gate.wait()
        }
        return try result.get()
    }
}

/// `onRoute`로 받은 화면, 받은 순서대로.
@MainActor
final class ReviewRouteRecorder {
    private(set) var routes: [SessionRoute] = []

    func route(_ route: SessionRoute) {
        routes.append(route)
    }
}

enum ReviewSaveFixtures {
    static let offline = APIError.network(.notConnectedToInternet)
    static let sessionClosed = APIError.server(status: 409, code: "SESSION_CLOSED", message: "이미 마친 독서예요")
    static let reviewNotReady = APIError.server(
        status: 409, code: "REVIEW_NOT_READY", message: "아직 소화 중인 사진이 있어요")
    static let invalidState = APIError.server(status: 409, code: "INVALID_STATE", message: "다시 불러와 주세요")
    static let invalidSelection = APIError.server(
        status: 422, code: "INVALID_SELECTION", message: "고른 문장을 확인해 주세요")
    static let idempotencyInProgress = APIError.server(
        status: 409, code: "IDEMPOTENCY_IN_PROGRESS", message: "잠시 뒤에 다시 해 주세요")

    /// 직접 입력을 쓸 수 있는 설정.
    static let manualConfig = ReviewSelectFixtures.config(manualTextMaxLength: 500, reviewManualTextsMax: 10)

    static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    /// 그 세션의 응답(다 소화한 사진만이면 마치기가 켜진다).
    static func fresh(sessionId: String, _ photos: [ReviewPhoto]) -> Result<ReviewFetch, APIError> {
        var review = ReviewFixtures.review(photos, pollAfterMs: nil)
        review.sessionId = sessionId
        return .success(.fresh(review, etag: ReviewFixtures.etag))
    }

    /// `ready` 사진 한 장, 표시 [3,4]·[7,7].
    static func readyPhoto(_ photoId: String, shotOrder: Int) -> ReviewPhoto {
        ReviewFixtures.photo(
            photoId, shotOrder: shotOrder, status: .ready,
            marked: [ReviewFixtures.marked(3, 4), ReviewFixtures.marked(7, 7)],
            recommended: [ReviewFixtures.recommended(5)])
    }
}

/// 저장·마치기 API와 큐를 받는 `ReviewModel` 하나와 그 가짜.
@MainActor
struct ReviewSaveHarness {
    let model: ReviewModel
    let reviewAPI: FakeReviewAPI
    let saveAPI: FakeReviewSaveAPI
    let upload: UploadQueueHarness
    let closes: ReviewCloseRecorder
    let routes: ReviewRouteRecorder

    init(
        reviewAPI: FakeReviewAPI,
        saveAPI: FakeReviewSaveAPI = FakeReviewSaveAPI(),
        upload: UploadQueueHarness,
        sessionId: String = ReviewFixtures.sessionId,
        config: AppConfig? = nil
    ) {
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(ReviewFixtures.start)
        let closes = ReviewCloseRecorder()
        let routes = ReviewRouteRecorder()
        self.reviewAPI = reviewAPI
        self.saveAPI = saveAPI
        self.upload = upload
        self.closes = closes
        self.routes = routes
        self.model = ReviewModel(
            sessionId: sessionId,
            reviewAPI: reviewAPI,
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: upload.queue,
            now: { clock.now },
            onClose: { closes.close() },
            sentencesAPI: NoReviewSentencesAPI(),
            config: { config },
            saveAPI: saveAPI,
            onRoute: { routes.route($0) }
        )
    }
}

enum ReviewSaveWaiting {
    /// 메인 액터에서 `condition`이 참이 될 때까지 기다린다. 시간 안에 참이 되면 true.
    @MainActor
    static func until(timeout: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }
}
