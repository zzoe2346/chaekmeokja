import Testing

@testable import Chaekmeokja

/// 예시 책 체험 안내: 누른 뒤 결과를 1초 보인 다음 다음 안내로 간다. 표시한 문장 단계만 바로 넘어간다.
@MainActor
@Suite
struct ReviewCoachResultTests {
    @Test("결과를 보이는 시간 → 1초")
    func resultDurationIsOneSecond() {
        #expect(ReviewCoach.resultDuration == .seconds(1))
    }

    @Test("표시한 문장 단계에서 카드를 누르면 → 결과 보기 없이 바로 별 단계(대조군)")
    func markedStepMovesAtOnce() {
        let harness = CoachHarness()
        let coach = harness.coach
        coach.tappedMarked()
        #expect(coach.step == .stars)
        #expect(!coach.isShowingResult)
        #expect(harness.gate.shownCount == 0)
    }

    @Test(
        "별, AI 추천, 묶기, 나누기, 표시 안 한 문장 단계에서 그 동작을 하면 → 결과를 보이는 동안(isShowingResult) 그 단계에 머물고, 기다림이 끝나야 다음 단계",
        .timeLimit(.minutes(1))
    )
    func eachStepShowsResultBeforeMoving() async {
        let harness = CoachHarness()
        let coach = harness.coach
        let gate = harness.gate
        coach.tappedMarked()

        coach.observe(markedLevel: 4, recommendedSelected: false, merged: false, completing: false)
        await gate.arrival()
        #expect(coach.isShowingResult)
        #expect(coach.step == .stars)
        #expect(gate.shownCount == 1)
        await harness.passResult()
        #expect(!coach.isShowingResult)
        #expect(coach.step == .ai)

        coach.observe(markedLevel: 4, recommendedSelected: true, merged: false, completing: false)
        await gate.arrival()
        #expect(coach.isShowingResult)
        #expect(coach.step == .ai)
        #expect(gate.shownCount == 2)
        await harness.passResult()
        #expect(!coach.isShowingResult)
        #expect(coach.step == .merge)

        coach.observe(markedLevel: 4, recommendedSelected: true, merged: true, completing: false)
        await gate.arrival()
        #expect(coach.isShowingResult)
        #expect(coach.step == .merge)
        #expect(gate.shownCount == 3)
        await harness.passResult()
        #expect(!coach.isShowingResult)
        #expect(coach.step == .split)

        coach.observe(markedLevel: 4, recommendedSelected: true, merged: false, completing: false)
        await gate.arrival()
        #expect(coach.isShowingResult)
        #expect(coach.step == .split)
        #expect(gate.shownCount == 4)
        await harness.passResult()
        #expect(!coach.isShowingResult)
        #expect(coach.step == .other)

        coach.observe(
            markedLevel: 4, recommendedSelected: true, merged: false, completing: false, othersExpanded: true,
            otherSelected: true)
        await gate.arrival()
        #expect(coach.isShowingResult)
        #expect(coach.step == .other)
        #expect(gate.shownCount == 5)
        await harness.passResult()
        #expect(!coach.isShowingResult)
        #expect(coach.step == .done)
    }

    @Test(
        "결과를 보이는 동안 같은 상태가 또 와도 → 기다림은 한 번이고 한 단계만 넘어간다",
        .timeLimit(.minutes(1))
    )
    func repeatedStateWhileShowingMovesOnce() async {
        let harness = CoachHarness()
        let coach = harness.coach
        let gate = harness.gate
        coach.tappedMarked()

        // 별을 매기면서 AI 추천도 이미 고른 상태가 거듭 온다.
        coach.observe(markedLevel: 4, recommendedSelected: true, merged: false, completing: false)
        await gate.arrival()
        coach.observe(markedLevel: 4, recommendedSelected: true, merged: false, completing: false)
        coach.observe(markedLevel: 5, recommendedSelected: true, merged: false, completing: false)
        #expect(coach.step == .stars)
        #expect(gate.shownCount == 1)

        await harness.passResult()
        #expect(coach.step == .ai)
        #expect(gate.shownCount == 1)
    }
}
