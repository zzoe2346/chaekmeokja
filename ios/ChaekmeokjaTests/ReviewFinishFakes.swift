import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 되짚어 보기 마치기(문장 ID까지 받는 `finishReview`)와 고른 울림 저장 테스트가 쓰는 가짜와 도우미.

/// 마치기 응답의 `highlightIds`까지 돌려주는 `ReviewSaveAPI` 가짜.
///
/// - `finishReview`: 넣은 결과를 차례로, 다 쓰면 `next` `action`·`highlightIds` [].
/// - `completeReview`: 부르면 기록만 하고 `action`(`finishReview`를 쓰지 않으면 문장 ID를 받지 못한다).
/// - 저장(`saveDraft`)은 늘 성공한다.
final class FakeReviewFinishAPI: ReviewSaveAPI, Sendable {
    struct Call: Sendable, Equatable {
        let sessionId: String
        let idempotencyKey: String
    }

    private struct State {
        var finishScript: [Result<ReviewCompletion, APIError>] = []
        var finishCalls: [Call] = []
        var completeCalls: [Call] = []
    }

    private let state = Mutex(State())

    /// `finishReview` 호출, 받은 순서대로.
    var finishCalls: [Call] {
        state.withLock { $0.finishCalls }
    }

    /// `completeReview` 호출, 받은 순서대로.
    var completeCalls: [Call] {
        state.withLock { $0.completeCalls }
    }

    /// 마치기 결과를 차례로 쓰도록 뒤에 더한다.
    func scriptFinish(_ results: Result<ReviewCompletion, APIError>...) {
        state.withLock { $0.finishScript.append(contentsOf: results) }
    }

    func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {}

    func completeReview(sessionId: String, idempotencyKey: String) async throws -> ReviewNext {
        state.withLock { $0.completeCalls.append(Call(sessionId: sessionId, idempotencyKey: idempotencyKey)) }
        return .action
    }

    func finishReview(sessionId: String, idempotencyKey: String) async throws -> ReviewCompletion {
        let result = state.withLock { state -> Result<ReviewCompletion, APIError> in
            state.finishCalls.append(Call(sessionId: sessionId, idempotencyKey: idempotencyKey))
            return state.finishScript.isEmpty
                ? .success(ReviewCompletion(next: .action, highlightIds: [])) : state.finishScript.removeFirst()
        }
        return try result.get()
    }
}

/// 마치기 뒤 문장마다 남긴 울림 저장(`saveFeeling`) 호출을 순서대로 남긴다.
@MainActor
final class ReviewFeelingRecorder {
    struct Call: Equatable {
        let highlightId: String
        let rating: Int
    }

    private(set) var calls: [Call] = []

    func save(_ highlightId: String, _ rating: Int) {
        calls.append(Call(highlightId: highlightId, rating: rating))
    }
}

/// `FakeReviewFinishAPI`를 받는 `ReviewModel` 하나. 다 소화한 사진 한 장(표시 [3,4]·[7,7])의 세션이라 마치기를 할 수 있다.
@MainActor
struct ReviewFinishHarness {
    let model: ReviewModel
    let saveAPI: FakeReviewFinishAPI
    let upload: UploadQueueHarness
    let routes: ReviewRouteRecorder
    let feelings: ReviewFeelingRecorder

    init(saveAPI: FakeReviewFinishAPI, upload: UploadQueueHarness, sessionId: String = "se_1") {
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(ReviewFixtures.start)
        let closes = ReviewCloseRecorder()
        let routes = ReviewRouteRecorder()
        let feelings = ReviewFeelingRecorder()
        self.saveAPI = saveAPI
        self.upload = upload
        self.routes = routes
        self.feelings = feelings
        self.model = ReviewModel(
            sessionId: sessionId,
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(sessionId: sessionId, [ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1)])),
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: upload.queue,
            now: { clock.now },
            onClose: { closes.close() },
            sentencesAPI: NoReviewSentencesAPI(),
            config: { nil },
            saveAPI: saveAPI,
            onRoute: { routes.route($0) },
            saveFeeling: { highlightId, rating in feelings.save(highlightId, rating) }
        )
    }
}
