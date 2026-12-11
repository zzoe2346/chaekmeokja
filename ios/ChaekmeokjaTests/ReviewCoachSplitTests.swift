import Testing

@testable import Chaekmeokja

/// 5단계(전체 보기)에서 안내대로 나누기를 누르면 다음 단계로 넘어간다.
@MainActor
@Suite
struct ReviewCoachSplitTests {
    private final class FinishCounter {
        var count = 0
    }

    private func coachAtOverview() -> (ReviewCoach, FinishCounter) {
        let counter = FinishCounter()
        let coach = ReviewCoach(sessionId: "ss_sample") { counter.count += 1 }
        coach.tappedMarked()
        coach.observe(markedLevel: 3, recommendedSelected: false, merged: false, completing: false)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: false, completing: false)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: true, completing: false)
        return (coach, counter)
    }

    @Test("5단계에서 나누기를 눌러 묶음이 풀림 → 6단계(마치기)로 넘어가고, 마치면 한 번 끝난다 / 묶인 채면 5단계 그대로(대조)")
    func splitMovesToDone() {
        let (kept, _) = coachAtOverview()
        kept.observe(markedLevel: 3, recommendedSelected: true, merged: true, completing: false)
        #expect(kept.step == .overview)

        let (coach, counter) = coachAtOverview()
        #expect(coach.step == .overview)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: false, completing: false)
        #expect(coach.step == .done)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: false, completing: true)
        #expect(coach.step == nil)
        #expect(counter.count == 1)
    }
}
