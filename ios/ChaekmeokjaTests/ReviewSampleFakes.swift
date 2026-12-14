import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 예시 책 되짚어 보기(체험, 연습) 테스트가 쓰는 가짜와 도우미.

/// 받은 저장(draft)과 마치기 호출을 모두 남기는 `ReviewSaveAPI` 가짜. 늘 성공한다.
final class RecordingReviewSaveAPI: ReviewSaveAPI, Sendable {
    private struct State {
        var drafts: [ReviewDraftRequest] = []
        var finishCount = 0
    }

    private let state = Mutex(State())

    /// `saveDraft`가 받은 draft, 받은 순서대로.
    var drafts: [ReviewDraftRequest] {
        state.withLock { $0.drafts }
    }

    /// 마치기(`completeReview`, `finishReview`)를 받은 수.
    var finishCount: Int {
        state.withLock { $0.finishCount }
    }

    func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {
        state.withLock { $0.drafts.append(draft) }
    }

    func completeReview(sessionId: String, idempotencyKey: String) async throws {
        state.withLock { $0.finishCount += 1 }
    }

    func finishReview(sessionId: String, idempotencyKey: String) async throws -> ReviewCompletion {
        state.withLock { $0.finishCount += 1 }
        return ReviewCompletion(highlightIds: [])
    }
}

enum ReviewSampleFixtures {
    static let sessionId = "ss_sample"

    static func range(_ idx: Int) -> ReviewRange {
        ReviewRange(start: idx, end: idx)
    }

    /// 문장 5개(0~4)인 쪽 한 장. 표시한 문장 하나와 AI 추천 문장 하나, 나머지 셋은 그 밖의 문장.
    static func photo(marked: Int, recommended: Int, draft: ReviewDraft? = nil) -> ReviewPhoto {
        ReviewFixtures.photo(
            "ph_sample", shotOrder: 1, status: .ready,
            marked: [ReviewFixtures.marked(marked, marked)],
            recommended: [ReviewFixtures.recommended(recommended)],
            draft: draft)
    }

    /// 같은 쪽의 문장 목록(`GET /photos/{id}/sentences`).
    static func sentences(marked: Int, recommended: Int) -> [ReviewSentence] {
        (0..<5).map {
            ReviewSentence(idx: $0, text: "문장 \($0)", marked: $0 == marked, recommended: $0 == recommended)
        }
    }
}

/// 사진 한 장(문장 5개)의 되짚어 보기 모델 하나. 저장과 마치기는 `RecordingReviewSaveAPI`가 받는다.
@MainActor
struct ReviewSampleHarness {
    enum Kind {
        /// 예시 책이 아닌 세션.
        case ownBook
        /// 온보딩의 예시 책 체험.
        case sample
        /// 홈 체험 카드로 연 연습 자리.
        case practice
    }

    let model: ReviewModel
    let saveAPI: RecordingReviewSaveAPI
    let closes: ReviewCloseRecorder
    let routes: ReviewRouteRecorder

    init(kind: Kind, marked: Int = 2, recommended: Int = 3, draft: ReviewDraft? = nil) {
        let saveAPI = RecordingReviewSaveAPI()
        let closes = ReviewCloseRecorder()
        let routes = ReviewRouteRecorder()
        let sessionId = ReviewSampleFixtures.sessionId
        let reviewAPI = FakeReviewAPI(
            ReviewSaveFixtures.fresh(
                sessionId: sessionId,
                [ReviewSampleFixtures.photo(marked: marked, recommended: recommended, draft: draft)]))
        let sentencesAPI = FakeReviewSentencesAPI(
            .success(ReviewSampleFixtures.sentences(marked: marked, recommended: recommended)))
        let photosAPI = NoPhotosAPI()
        let imageLoader = PhotoImageLoader(
            photosAPI: photosAPI, fetcher: EphemeralImageFetcher(), now: { MySentencesFixtures.now })
        self.saveAPI = saveAPI
        self.closes = closes
        self.routes = routes
        switch kind {
        case .ownBook, .sample:
            model = ReviewModel(
                sessionId: sessionId,
                reviewAPI: reviewAPI,
                photosAPI: photosAPI,
                imageLoader: imageLoader,
                uploadQueue: nil,
                onClose: { closes.close() },
                sentencesAPI: sentencesAPI,
                saveAPI: saveAPI,
                onRoute: { routes.route($0) },
                isSample: kind == .sample
            )
        case .practice:
            model = ReviewModel(
                sessionId: sessionId,
                reviewAPI: reviewAPI,
                photosAPI: photosAPI,
                imageLoader: imageLoader,
                uploadQueue: nil,
                onClose: { closes.close() },
                sentencesAPI: sentencesAPI,
                saveAPI: saveAPI,
                onRoute: { routes.route($0) },
                isSample: true,
                isPractice: true
            )
        }
    }

    /// 화면을 열고 이 쪽의 문장까지 받는다(체험 안내는 다른 문장 목록을 펴게 한다).
    func open() async {
        await model.onAppear()
        await model.loadSentences()
    }

    /// 지금 고른 범위, 앞에서부터.
    var selected: [ReviewRange] {
        model.rows.filter(\.isSelected).map(\.range)
    }
}
