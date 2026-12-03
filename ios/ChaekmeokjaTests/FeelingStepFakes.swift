import APIClient
import DesignSystem
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 되짚어 보기를 마친 뒤 문장마다 울림을 남기는 장(SEO-275) 테스트가 쓰는 가짜와 도우미.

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

/// `FakeReviewFinishAPI`를 받는 `ReviewModel` 하나. 다 소화한 사진 한 장의 세션이라 마치기를 할 수 있다.
@MainActor
struct ReviewFinishHarness {
    let model: ReviewModel
    let saveAPI: FakeReviewFinishAPI
    let upload: UploadQueueHarness
    let routes: ReviewRouteRecorder

    init(saveAPI: FakeReviewFinishAPI, upload: UploadQueueHarness, sessionId: String = "se_1") {
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(ReviewFixtures.start)
        let closes = ReviewCloseRecorder()
        let routes = ReviewRouteRecorder()
        self.saveAPI = saveAPI
        self.upload = upload
        self.routes = routes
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
            onRoute: { routes.route($0) }
        )
    }
}

enum FeelingStepFixtures {
    static let sessionId = "se_1"

    static let firstText = "작은 습관이 큰 차이를 만든다"
    static let secondText = "새는 알에서 나오려고 투쟁한다"
    static let thirdText = "지난 독서에서 남긴 문장"

    /// hl_2·hl_3·hl_1을 아는 감상 서버 가짜. 감상은 없다.
    static func server() -> FeelingFakeHighlightServer {
        FeelingFakeHighlightServer(
            FeelingFixtures.detail(id: "hl_2", text: firstText),
            FeelingFixtures.detail(id: "hl_3", text: secondText),
            FeelingFixtures.detail(id: "hl_1", text: thirdText)
        )
    }

    /// 기둥을 `after` 단계에 놓음.
    static func release(_ after: Int, before: Int? = nil) -> DSLightPillar.Release {
        DSLightPillar.Release(before: before, after: after)
    }
}

/// 감상 서버 가짜를 넘긴 울림 장 화면 모델 하나. 경로는 `routes`에 남는다.
@MainActor
struct FeelingStepHarness {
    let model: FeelingStepModel
    let server: FeelingFakeHighlightServer
    let routes: ReviewRouteRecorder

    init(highlightIds: [String], next: ReviewNext = .action, server: FeelingFakeHighlightServer) {
        let routes = ReviewRouteRecorder()
        self.server = server
        self.routes = routes
        self.model = FeelingStepModel(
            sessionId: FeelingStepFixtures.sessionId,
            highlightIds: highlightIds,
            next: next,
            store: FeelingFixtures.store(server),
            onRoute: { routes.route($0) }
        )
    }

    /// 화면을 띄우고 `onAppear()`(문장 상세 받기)가 끝나기를 기다린다.
    static func appeared(
        highlightIds: [String], next: ReviewNext = .action,
        server: FeelingFakeHighlightServer = FeelingStepFixtures.server()
    ) async -> FeelingStepHarness {
        let harness = FeelingStepHarness(highlightIds: highlightIds, next: next, server: server)
        await harness.model.onAppear()
        return harness
    }
}
