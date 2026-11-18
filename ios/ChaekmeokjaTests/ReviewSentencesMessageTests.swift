import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// TestFlight 1.0.0 (3): 연결되어 있는데 되짚어 보기 아래에 "인터넷에 연결되어 있지 않아요"가 남던 것.
/// 화면 `.task`가 취소한 문장 요청이 연결 실패로 보였고, 받기에 성공해도 안내를 지우지 않았다.
@MainActor
@Suite
struct ReviewSentencesMessageTests {
    private static let offline = "인터넷에 연결되어 있지 않아요"

    private func makeHarness(_ sentencesAPI: SequenceReviewSentencesAPI) -> SequenceSentencesHarness {
        SequenceSentencesHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)])],
                    pollAfterMs: nil
                )),
            sentencesAPI: sentencesAPI)
    }

    @Test("REV-14 문장 받기 연결 실패 → 안내. 다시 받기 성공 → 안내 지움")
    func clearsOfflineMessageAfterSuccess() async throws {
        let api = SequenceReviewSentencesAPI([
            .failure(.network(.notConnectedToInternet)), .success(ReviewSelectFixtures.sentences()),
        ])
        let model = makeHarness(api).model
        await model.onAppear()
        try #require(model.message == nil)

        #expect(await model.loadSentences() == false)
        #expect(model.message == Self.offline)

        #expect(await model.loadSentences() == true)
        #expect(model.message == nil)
        #expect(api.callCount == 2)
    }

    @Test("REV-14 URLSession 취소(.cancelled) → 안내 없음. 대조군: 진짜 연결 실패 → 안내")
    func cancelledRequestIsNotOffline() async throws {
        let api = SequenceReviewSentencesAPI([.failure(.network(.cancelled))])
        let model = makeHarness(api).model
        await model.onAppear()

        #expect(await model.loadSentences() == false)
        #expect(model.message == nil)

        // 대조군
        let offlineAPI = SequenceReviewSentencesAPI([.failure(.network(.notConnectedToInternet))])
        let offlineModel = makeHarness(offlineAPI).model
        await offlineModel.onAppear()
        #expect(await offlineModel.loadSentences() == false)
        #expect(offlineModel.message == Self.offline)
    }

    @Test("REV-14 화면 .task 취소로 끊긴 문장 요청(network(.unknown)) → 안내 없음")
    func cancelledTaskIsNotOffline() async throws {
        let api = SequenceReviewSentencesAPI([], waitsUntilCancelled: true)
        let model = makeHarness(api).model
        await model.onAppear()

        let task = Task { await model.loadSentences() }
        while api.callCount == 0 { await Task.yield() }
        task.cancel()

        #expect(await task.value == false)
        #expect(model.message == nil)
    }

    @Test("REV-14 늦게 실패한 요청보다 먼저 받은 문장이 있으면 → 안내 없음, true")
    func lateFailureAfterLoadedIsIgnored() async throws {
        let api = SequenceReviewSentencesAPI([.success(ReviewSelectFixtures.sentences())], holdsFirstCall: true)
        let model = makeHarness(api).model
        await model.onAppear()

        // 첫 요청은 잡아 두고, 둘째 요청이 먼저 받는다. 그 뒤 첫 요청이 연결 실패로 끝난다.
        let first = Task { await model.loadSentences() }
        while api.callCount == 0 { await Task.yield() }
        #expect(await model.loadSentences() == true)
        api.releaseFirst(with: .network(.networkConnectionLost))

        #expect(await first.value == true)
        #expect(model.message == nil)
    }
}

/// 부를 때마다 다음 결과를 돌려주는 문장 API 가짜.
/// `waitsUntilCancelled`면 취소될 때까지 기다렸다가 실제 클라이언트처럼 `network(.unknown)`을 던진다.
/// `holdsFirstCall`이면 첫 요청을 `releaseFirst`까지 잡아 둔다.
final class SequenceReviewSentencesAPI: ReviewSentencesAPI, Sendable {
    private struct State {
        var results: [Result<[ReviewSentence], APIError>]
        var callCount = 0
        var held: CheckedContinuation<[ReviewSentence], any Error>?
    }

    private let state: Mutex<State>
    private let waitsUntilCancelled: Bool
    private let holdsFirstCall: Bool

    init(
        _ results: [Result<[ReviewSentence], APIError>], waitsUntilCancelled: Bool = false,
        holdsFirstCall: Bool = false
    ) {
        self.state = Mutex(State(results: results))
        self.waitsUntilCancelled = waitsUntilCancelled
        self.holdsFirstCall = holdsFirstCall
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func releaseFirst(with error: APIError) {
        let held = state.withLock { state in
            defer { state.held = nil }
            return state.held
        }
        held?.resume(throwing: error)
    }

    func sentences(photoId: String) async throws -> [ReviewSentence] {
        let count = state.withLock { state in
            state.callCount += 1
            return state.callCount
        }
        if waitsUntilCancelled {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                throw APIError.from(error)
            }
        }
        if holdsFirstCall, count == 1 {
            return try await withCheckedThrowingContinuation { continuation in
                state.withLock { $0.held = continuation }
            }
        }
        let result = state.withLock { $0.results.isEmpty ? nil : $0.results.removeFirst() }
        return try (result ?? .failure(.network(.unknown))).get()
    }
}

/// 문장 API만 순서 가짜로 둔 `ReviewModel`.
@MainActor
private struct SequenceSentencesHarness {
    let model: ReviewModel

    init(reviewAPI: FakeReviewAPI, sentencesAPI: SequenceReviewSentencesAPI) {
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(ReviewFixtures.start)
        self.model = ReviewModel(
            sessionId: ReviewFixtures.sessionId,
            reviewAPI: reviewAPI,
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: nil,
            now: { clock.now },
            onClose: {},
            sentencesAPI: sentencesAPI,
            config: { nil }
        )
    }
}
