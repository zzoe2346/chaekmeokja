import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 되짚어 보기(S08) 고르기(나누기, 다시 합치기, 다른 문장, 직접 입력) 테스트가 쓰는 가짜와 도우미.

/// `GET /photos/{id}/sentences` 가짜. 어느 사진이든 넣은 결과를 돌려주고, 받은 `photoId`를 남긴다.
final class FakeReviewSentencesAPI: ReviewSentencesAPI, Sendable {
    private struct State {
        var result: Result<[ReviewSentence], APIError>
        var calls: [String] = []
    }

    private let state: Mutex<State>

    init(_ result: Result<[ReviewSentence], APIError>) {
        self.state = Mutex(State(result: result))
    }

    /// 받은 `photoId`, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    func sentences(photoId: String) async throws -> [ReviewSentence] {
        let result = state.withLock { state -> Result<[ReviewSentence], APIError> in
            state.calls.append(photoId)
            return state.result
        }
        return try result.get()
    }
}

enum ReviewSelectFixtures {
    /// 한 페이지 문장 idx 1~9. `marked`의 idx는 표시, `recommended`의 idx는 추천 꼬리표.
    static func sentences(marked: Set<Int> = [3, 4], recommended: Set<Int> = [5]) -> [ReviewSentence] {
        (1...9).map { idx in
            ReviewSentence(
                idx: idx, text: "문장 \(idx)", marked: marked.contains(idx), recommended: recommended.contains(idx))
        }
    }

    /// 직접 입력 상한만 넣은 설정.
    static func config(manualTextMaxLength: Int?, reviewManualTextsMax: Int?) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            manualTextMaxLength: manualTextMaxLength,
            reviewManualTextsMax: reviewManualTextsMax
        )
    }
}

/// 문장 API와 설정을 받는 `ReviewModel` 하나와 그 가짜. 원본 받기·큐는 쓰지 않는다.
@MainActor
struct ReviewSelectHarness {
    let model: ReviewModel
    let reviewAPI: FakeReviewAPI
    let sentencesAPI: FakeReviewSentencesAPI

    init(
        reviewAPI: FakeReviewAPI,
        sentencesAPI: FakeReviewSentencesAPI = FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences())),
        config: AppConfig? = nil
    ) {
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(ReviewFixtures.start)
        self.reviewAPI = reviewAPI
        self.sentencesAPI = sentencesAPI
        self.model = ReviewModel(
            sessionId: ReviewFixtures.sessionId,
            reviewAPI: reviewAPI,
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: nil,
            now: { clock.now },
            onClose: {},
            sentencesAPI: sentencesAPI,
            config: { config }
        )
    }
}
