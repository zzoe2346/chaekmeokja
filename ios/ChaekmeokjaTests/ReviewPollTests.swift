import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewPollTests {
    /// ready 1장, processing 1장. 서버는 `pollAfterMs`를 준다.
    private static func analyzing(pollAfterMs: Int?) -> Result<ReviewFetch, APIError> {
        ReviewFixtures.fresh(
            [
                ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                ReviewFixtures.photo("ph_2", shotOrder: 2, status: .processing),
            ],
            pollAfterMs: pollAfterMs
        )
    }

    @Test(
        "REV-01 V47 pollAfterMs 2000 → 2초 뒤 If-None-Match가 받은 ETag인 요청 1번. 304 → 화면 그대로. 대조군: pollAfterMs null → 다시 부르지 않음 / 화면이 사라짐 → 다시 부르지 않음 / 앱이 뒤로 감 → 0번, 앞으로 옴 → 바로 1번"
    )
    func pollsWithETagAfterInterval() async throws {
        let reviewAPI = FakeReviewAPI(Self.analyzing(pollAfterMs: 2000), .success(.notModified))
        let harness = ReviewHarness(reviewAPI: reviewAPI)

        await harness.model.onAppear()

        #expect(reviewAPI.calls == [ReviewLoadCall(sessionId: "se_1", ifNoneMatch: nil)])
        #expect(harness.model.photos.map(\.photoId) == ["ph_1", "ph_2"])
        #expect(harness.model.stripCells.map(\.status) == [.done, .reading])

        // 2초가 되기 전 → 부르지 않음
        harness.clock.set(ReviewFixtures.after(seconds: 1.999))
        await harness.model.pollIfDue()

        #expect(reviewAPI.callCount == 1)

        // 2초 뒤 → 받은 ETag로 1번. 같은 때 또 물어도 더 부르지 않음
        harness.clock.set(ReviewFixtures.after(seconds: 2))
        await harness.model.pollIfDue()
        await harness.model.pollIfDue()

        #expect(
            reviewAPI.calls == [
                ReviewLoadCall(sessionId: "se_1", ifNoneMatch: nil),
                ReviewLoadCall(sessionId: "se_1", ifNoneMatch: #""e1""#),
            ])
        // 304 → 화면 그대로
        #expect(harness.model.loadState == .loaded)
        #expect(harness.model.photos.map(\.photoId) == ["ph_1", "ph_2"])
        #expect(harness.model.photos.map(\.status) == [.ready, .processing])
        #expect(harness.model.positionText == "1 / 2")
        #expect(harness.model.stripCells.map(\.status) == [.done, .reading])

        // 304 뒤에도 같은 ETag, 304를 받은 때부터 다시 잰다
        harness.clock.set(ReviewFixtures.after(seconds: 4))
        await harness.model.pollIfDue()

        #expect(reviewAPI.callCount == 3)
        #expect(reviewAPI.calls.last == ReviewLoadCall(sessionId: "se_1", ifNoneMatch: #""e1""#))

        // 대조군: pollAfterMs null → 다시 부르지 않음
        let noPollAPI = FakeReviewAPI(
            ReviewFixtures.fresh(
                [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                pollAfterMs: nil
            ))
        let noPoll = ReviewHarness(reviewAPI: noPollAPI)
        await noPoll.model.onAppear()
        noPoll.clock.set(ReviewFixtures.after(seconds: 10))
        await noPoll.model.pollIfDue()

        #expect(noPollAPI.callCount == 1)

        // 대조군: 화면이 사라짐 → 다시 부르지 않음
        let hiddenAPI = FakeReviewAPI(Self.analyzing(pollAfterMs: 2000), .success(.notModified))
        let hidden = ReviewHarness(reviewAPI: hiddenAPI)
        await hidden.model.onAppear()
        hidden.model.onDisappear()
        hidden.clock.set(ReviewFixtures.after(seconds: 2))
        await hidden.model.pollIfDue()

        #expect(hiddenAPI.callCount == 1)

        // 대조군: 앱이 뒤로 감 → 0번, 앞으로 옴 → 바로 1번
        let backgroundAPI = FakeReviewAPI(Self.analyzing(pollAfterMs: 2000), .success(.notModified))
        let background = ReviewHarness(reviewAPI: backgroundAPI)
        await background.model.onAppear()
        background.model.sceneDidEnterBackground()
        background.clock.set(ReviewFixtures.after(seconds: 2))
        await background.model.pollIfDue()

        #expect(backgroundAPI.callCount == 1)

        await background.model.sceneBecameActive()

        #expect(
            backgroundAPI.calls == [
                ReviewLoadCall(sessionId: "se_1", ifNoneMatch: nil),
                ReviewLoadCall(sessionId: "se_1", ifNoneMatch: #""e1""#),
            ])

        // 간격이 다 차지 않았어도 앞으로 오면 바로 부른다(지난 불러오기 + 1초)
        background.model.sceneDidEnterBackground()
        background.clock.set(ReviewFixtures.after(seconds: 3))
        await background.model.sceneBecameActive()

        #expect(backgroundAPI.callCount == 3)
        #expect(backgroundAPI.calls.last == ReviewLoadCall(sessionId: "se_1", ifNoneMatch: #""e1""#))
    }
}
