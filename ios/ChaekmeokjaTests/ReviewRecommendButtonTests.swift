import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// `POST .../recommendation` 가짜. 넣은 결과를 차례로 돌려주고, 다 쓰면 `pending`.
final class FakeReviewRecommendAPI: ReviewRecommendAPI, Sendable {
    private struct State {
        var results: [Result<ReviewRecommendation, APIError>]
        var calls: [String] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<ReviewRecommendation, APIError>...) {
        state = Mutex(State(results: results))
    }

    /// 받은 호출("세션 사진"), 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    func requestRecommendation(sessionId: String, photoId: String) async throws -> ReviewRecommendation {
        let result = state.withLock { state in
            state.calls.append("\(sessionId) \(photoId)")
            return state.results.isEmpty ? .success(.pending) : state.results.removeFirst()
        }
        return try result.get()
    }
}

/// AI 추천을 버튼으로 받기. 추천이 `none`이면 버튼, 누르면 고르는 중 줄, 도착하면 카드가 하나씩 나타난다.
@MainActor
@Suite
struct ReviewRecommendButtonTests {
    private struct Harness {
        let model: ReviewModel
        let reviewAPI: FakeReviewAPI
        let recommendAPI: FakeReviewRecommendAPI
        let clock: CleanupClock
    }

    private static func harness(_ reviewAPI: FakeReviewAPI, _ recommendAPI: FakeReviewRecommendAPI) -> Harness {
        let clock = CleanupClock(ReviewFixtures.start)
        let loaderNow = MySentencesFixtures.now
        let model = ReviewModel(
            sessionId: ReviewFixtures.sessionId,
            reviewAPI: reviewAPI,
            photosAPI: NoPhotosAPI(),
            imageLoader: PhotoImageLoader(
                photosAPI: NoPhotosAPI(), fetcher: PhotoRecordingFetcher(.failure(URLError(.badServerResponse))),
                now: { loaderNow }),
            uploadQueue: nil,
            now: { clock.now },
            onClose: {},
            revealStep: .zero,
            recommendAPI: recommendAPI
        )
        return Harness(model: model, reviewAPI: reviewAPI, recommendAPI: recommendAPI, clock: clock)
    }

    /// 다 읽은 사진. 1번 문장 표시, 추천 상태는 `recommendation`, 추천은 `recommended`의 문장 번호.
    private static func photo(
        _ photoId: String, shotOrder: Int, _ recommendation: ReviewRecommendation, recommended: [Int] = [],
        draft: ReviewDraft? = nil
    ) -> ReviewPhoto {
        var photo = ReviewFixtures.photo(
            photoId, shotOrder: shotOrder, status: .ready, marked: [ReviewFixtures.marked(1, 1)],
            recommended: recommended.map(ReviewFixtures.recommended), draft: draft)
        photo.recommendation = recommendation
        return photo
    }

    private static func range(_ idx: Int) -> ReviewRange {
        ReviewRange(start: idx, end: idx)
    }

    @Test(
        "LATE-REC 추천 none → 버튼. 누르면 POST 1번, 고르는 중 줄, 다시 받기. 고르는 중에도 마칠 수 있음. 도착(5, 7) → 줄이 사라지고 카드는 숨겨 두었다가 하나씩 드러남. 고른 것은 표시 1번 그대로(추천을 미리 고르지 않음)"
    )
    func requestShowsPendingThenRevealsCards() async throws {
        let reviewAPI = FakeReviewAPI(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .none)], pollAfterMs: nil))
        let h = Self.harness(reviewAPI, FakeReviewRecommendAPI(.success(.pending)))
        await h.model.onAppear()

        #expect(h.model.recommendSlot == .button)

        reviewAPI.script(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .pending)], pollAfterMs: 2000))
        await h.model.requestRecommendation()

        #expect(h.recommendAPI.calls == ["se_1 ph_1"])
        #expect(h.model.recommendSlot == .pending)
        #expect(reviewAPI.callCount == 2)
        #expect(h.model.canComplete)
        #expect(h.model.rows.map(\.range) == [Self.range(1)])

        reviewAPI.script(
            ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .done, recommended: [5, 7])], pollAfterMs: nil))
        h.clock.set(ReviewFixtures.after(seconds: 2))
        await h.model.pollIfDue()

        #expect(reviewAPI.callCount == 3)
        #expect(h.model.recommendSlot == .hidden)
        #expect(h.model.revealingPhotoId == "ph_1")
        #expect(h.model.rows.map(\.range) == [Self.range(1)])

        await h.model.revealArrivedRecommendations()

        #expect(h.model.revealingPhotoId == nil)
        #expect(h.model.rows.map(\.range) == [Self.range(1), Self.range(5), Self.range(7)])
        #expect(h.model.rows.map(\.kind) == [.marked, .recommended, .recommended])
        #expect(h.model.rows.map(\.isSelected) == [true, false, false])
        #expect(h.model.selection(photoId: "ph_1")?.ranges == [Self.range(1)])
    }

    @Test(
        "LATE-REC 사진1에서 받기 → 사진2로 넘김 → 다시 받기에서 사진1 done → 사진2 자리·선택·줄·버튼 그대로, 움직임 없음. 도착 전 사진1로 돌아오면 고르는 중 줄 그대로. 사진1로 돌아가면 추천 2개가 이미 있음. 대조군: 사진1을 보는 중 도착하면 도착 움직임 값이 켜짐"
    )
    func arrivalOnHiddenPhotoDoesNotDisturbCurrent() async throws {
        let none = [Self.photo("ph_1", shotOrder: 1, .none), Self.photo("ph_2", shotOrder: 2, .none)]
        let pending = [Self.photo("ph_1", shotOrder: 1, .pending), Self.photo("ph_2", shotOrder: 2, .none)]
        let done = [
            Self.photo("ph_1", shotOrder: 1, .done, recommended: [5, 7]), Self.photo("ph_2", shotOrder: 2, .none),
        ]
        let reviewAPI = FakeReviewAPI(ReviewFixtures.fresh(none, pollAfterMs: nil))
        let h = Self.harness(reviewAPI, FakeReviewRecommendAPI(.success(.pending)))
        await h.model.onAppear()
        reviewAPI.script(ReviewFixtures.fresh(pending, pollAfterMs: 2000))
        await h.model.requestRecommendation()
        #expect(h.model.recommendSlot == .pending)

        h.model.showNext()
        h.model.toggle(Self.range(1))
        let before = (h.model.index, h.model.rows, h.model.selection(photoId: "ph_2"), h.model.recommendSlot)
        #expect(before.0 == 1)
        #expect(before.3 == .button)
        #expect(before.2?.ranges == [])

        // 도착 전 사진1로 돌아오면 고르는 중 줄 그대로
        reviewAPI.script(ReviewFixtures.fresh(pending, pollAfterMs: 2000))
        h.clock.set(ReviewFixtures.after(seconds: 2))
        await h.model.pollIfDue()
        h.model.showPrevious()
        #expect(h.model.recommendSlot == .pending)
        h.model.showNext()

        reviewAPI.script(ReviewFixtures.fresh(done, pollAfterMs: nil))
        h.clock.set(ReviewFixtures.after(seconds: 4))
        await h.model.pollIfDue()

        #expect(reviewAPI.callCount == 4)
        #expect(h.model.index == before.0)
        #expect(h.model.rows == before.1)
        #expect(h.model.selection(photoId: "ph_2") == before.2)
        #expect(h.model.recommendSlot == before.3)
        #expect(h.model.revealingPhotoId == nil)
        #expect(h.model.hiddenRecommendations.isEmpty)

        h.model.showPrevious()

        #expect(h.model.current?.photoId == "ph_1")
        #expect(h.model.revealingPhotoId == nil)
        #expect(h.model.recommendSlot == .hidden)
        #expect(h.model.rows.filter { $0.kind == .recommended }.map(\.range) == [Self.range(5), Self.range(7)])

        // 대조군: 사진1을 보는 중 도착 → 도착 움직임 값이 켜짐
        let watchAPI = FakeReviewAPI(ReviewFixtures.fresh(pending, pollAfterMs: 2000))
        let watch = Self.harness(watchAPI, FakeReviewRecommendAPI())
        await watch.model.onAppear()
        watchAPI.script(ReviewFixtures.fresh(done, pollAfterMs: nil))
        watch.clock.set(ReviewFixtures.after(seconds: 2))
        await watch.model.pollIfDue()

        #expect(watch.model.revealingPhotoId == "ph_1")
        #expect(watch.model.hiddenRecommendations["ph_1"] == [Self.range(5), Self.range(7)])
    }

    @Test(
        "LATE-REC 받기 실패: 500 → 버튼으로 돌아가고 곁에 \"잠시 뒤에 다시 해 주세요\", 다시 받지 않음 / 연결 실패 → 연결 문구 / 다시 눌러 성공 → 문구 지움, 고르는 중"
    )
    func requestFailureShowsInlineError() async throws {
        let reviewAPI = FakeReviewAPI(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .none)], pollAfterMs: nil))
        let h = Self.harness(
            reviewAPI,
            FakeReviewRecommendAPI(
                .failure(ReviewFixtures.serverError), .failure(ReviewFixtures.offline), .success(.pending)))
        await h.model.onAppear()

        await h.model.requestRecommendation()

        #expect(h.model.recommendSlot == .button)
        #expect(h.model.recommendError == ErrorText.retryLater)
        #expect(reviewAPI.callCount == 1)

        await h.model.requestRecommendation()

        #expect(h.model.recommendError == ErrorText.offline)

        reviewAPI.script(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .pending)], pollAfterMs: 2000))
        await h.model.requestRecommendation()

        #expect(h.model.recommendError == nil)
        #expect(h.model.recommendSlot == .pending)
        #expect(h.recommendAPI.calls.count == 3)
    }

    @Test(
        "LATE-REC 받은 뒤 늦게 온 옛 응답(none) → 고르는 중 그대로(버튼이 되살아나지 않음). 받기가 이미 done → 다시 받아 추천이 도착처럼 드러남"
    )
    func staleNoneKeepsPendingAndDoneArrives() async throws {
        let reviewAPI = FakeReviewAPI(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .none)], pollAfterMs: nil))
        let h = Self.harness(reviewAPI, FakeReviewRecommendAPI(.success(.pending)))
        await h.model.onAppear()
        reviewAPI.script(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .none)], pollAfterMs: nil))

        await h.model.requestRecommendation()

        #expect(h.model.recommendSlot == .pending)

        let doneAPI = FakeReviewAPI(ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .none)], pollAfterMs: nil))
        let already = Self.harness(doneAPI, FakeReviewRecommendAPI(.success(.done)))
        await already.model.onAppear()
        doneAPI.script(
            ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .done, recommended: [5])], pollAfterMs: nil))

        await already.model.requestRecommendation()

        #expect(already.model.revealingPhotoId == "ph_1")
        #expect(already.model.recommendSlot == .hidden)
    }

    @Test(
        "LATE-REC 추천 자리: done·추천 0개 → \"찾지 못했어요\" / done·추천 있음 → 없음 / unavailable·unknown → 없음 / 읽는 중 사진 → 없음. 대조군: none → 버튼"
    )
    func slotForEachRecommendation() async throws {
        func slot(_ photo: ReviewPhoto) async -> ReviewRecommendSlot {
            let h = Self.harness(
                FakeReviewAPI(ReviewFixtures.fresh([photo], pollAfterMs: nil)), FakeReviewRecommendAPI())
            await h.model.onAppear()
            return h.model.recommendSlot
        }

        #expect(await slot(Self.photo("ph_1", shotOrder: 1, .done)) == .notFound)
        #expect(await slot(Self.photo("ph_1", shotOrder: 1, .done, recommended: [5])) == .hidden)
        #expect(await slot(Self.photo("ph_1", shotOrder: 1, .unavailable)) == .hidden)
        #expect(await slot(Self.photo("ph_1", shotOrder: 1, .unknown)) == .hidden)
        #expect(await slot(ReviewFixtures.photo("ph_1", shotOrder: 1, status: .processing)) == .hidden)
        #expect(await slot(Self.photo("ph_1", shotOrder: 1, .none)) == .button)
    }

    @Test(
        "LATE-REC 이미 고른 문장(5번)에 추천이 오면 → 선택은 그대로 5번 하나 더, 그 줄은 고른 채 추천 꼬리표만 붙음"
    )
    func arrivalTagsPickedSentence() async throws {
        let draft = ReviewFixtures.draft(selections: [Self.range(1), Self.range(5)])
        let reviewAPI = FakeReviewAPI(
            ReviewFixtures.fresh([Self.photo("ph_1", shotOrder: 1, .pending, draft: draft)], pollAfterMs: 2000))
        let h = Self.harness(reviewAPI, FakeReviewRecommendAPI())
        await h.model.onAppear()
        #expect(h.model.rows.map(\.kind) == [.marked, .other])

        reviewAPI.script(
            ReviewFixtures.fresh(
                [Self.photo("ph_1", shotOrder: 1, .done, recommended: [5, 7], draft: draft)], pollAfterMs: nil))
        h.clock.set(ReviewFixtures.after(seconds: 2))
        await h.model.pollIfDue()
        await h.model.revealArrivedRecommendations()

        #expect(h.model.selection(photoId: "ph_1")?.ranges == [Self.range(1), Self.range(5)])
        #expect(h.model.rows.map(\.range) == [Self.range(1), Self.range(5), Self.range(7)])
        #expect(h.model.rows.map(\.isSelected) == [true, true, false])
        #expect(h.model.rows.map(\.kind) == [.marked, .recommended, .recommended])
    }
}
