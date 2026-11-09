import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReadingTimerTests {
    @Test("SES-02 V13 고정 시계 startedAt + 47분 18초 → \"47:18\" / + 1시간 2분 3초 → \"1:02:03\"")
    func elapsedTextFormats() async throws {
        let clock = CleanupClock(ReadingFixtures.afterStart(minutes: 47, seconds: 18))
        let harness = ReadingHarness(clock: clock)
        #expect(harness.model.elapsedText == nil)

        await harness.model.onAppear()

        #expect(harness.sessionAPI.sessionCalls == ["se_1"])
        #expect(harness.model.elapsedText == "47:18")

        clock.set(ReadingFixtures.afterStart(hours: 1, minutes: 2, seconds: 3))

        #expect(harness.model.elapsedText == "1:02:03")
    }

    @Test(
        "SES-02 V66 startedAt + 10분에 모델을 새로 만듦 → \"10:00\". 뒤로 갔다가 + 25분에 앞으로 옴 → \"25:00\". 대조군: + 5분에 만들고 시계 + 10분 → \"10:00\""
    )
    func elapsedTextCountsFromStartedAt() async throws {
        let clock = CleanupClock(ReadingFixtures.afterStart(minutes: 10))
        let harness = ReadingHarness(clock: clock)

        await harness.model.onAppear()

        #expect(harness.model.elapsedText == "10:00")

        // 앱이 뒤로 갔다가 + 25분에 앞으로 옴
        clock.set(ReadingFixtures.afterStart(minutes: 25))
        await harness.model.sceneBecameActive()

        #expect(harness.model.elapsedText == "25:00")

        // 대조군: 모델 만든 시각이 아니라 startedAt 기준
        let laterClock = CleanupClock(ReadingFixtures.afterStart(minutes: 5))
        let later = ReadingHarness(clock: laterClock)
        await later.model.onAppear()
        laterClock.set(ReadingFixtures.afterStart(minutes: 10))

        #expect(later.model.elapsedText == "10:00")
    }
}
