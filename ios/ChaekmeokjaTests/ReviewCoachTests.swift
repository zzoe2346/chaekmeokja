import CoreGraphics
import DesignSystem
import Testing

@testable import Chaekmeokja

/// 예시 책 되짚어 보기 코치마크 7단계: 사용자가 직접 해야 넘어가고, 끝나면 한 번 알린다.
@MainActor
@Suite
struct ReviewCoachTests {
    private final class FinishCounter {
        var count = 0
    }

    private func makeCoach() -> (ReviewCoach, FinishCounter) {
        let counter = FinishCounter()
        let coach = ReviewCoach(sessionId: "ss_sample") { counter.count += 1 }
        return (coach, counter)
    }

    @Test("코치마크 처음 → 1단계(표시한 문장). 카드를 누르기 전에는 다른 상태가 바뀌어도 넘어가지 않는다")
    func startsAtMarked() {
        let (coach, _) = makeCoach()
        #expect(coach.step == .marked)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: true, completing: false)
        #expect(coach.step == .marked)
        coach.tappedMarked()
        #expect(coach.step == .stars)
    }

    @Test(
        "단계마다 그 동작을 하면 → 별, AI 추천, 묶기, 나누기, 표시 없는 문장, 마치기 순서로 넘어가고 마치면 한 번 끝난다",
        .timeLimit(.minutes(1))
    )
    func walksAllSteps() async {
        let harness = CoachHarness()
        let coach = harness.coach
        #expect(ReviewCoach.Step.total == 7)
        coach.tappedMarked()
        coach.observe(markedLevel: nil, recommendedSelected: true, merged: false, completing: false)
        #expect(coach.step == .stars)
        await harness.observe(markedLevel: 5, recommendedSelected: false, merged: false)
        #expect(coach.step == .ai)
        await harness.observe(markedLevel: 5, recommendedSelected: true, merged: false)
        #expect(coach.step == .merge)
        await harness.observe(markedLevel: 5, recommendedSelected: true, merged: true)
        #expect(coach.step == .split)
        await harness.observe(markedLevel: 5, recommendedSelected: true, merged: false)
        #expect(coach.step == .other)
        // 펼치기만 해서는 넘어가지 않는다. 표시도 추천도 없는 문장을 골라야 넘어간다.
        coach.observe(
            markedLevel: 5, recommendedSelected: true, merged: false, completing: false, othersExpanded: true)
        #expect(coach.step == .other)
        await harness.observe(
            markedLevel: 5, recommendedSelected: true, merged: false, othersExpanded: true, otherSelected: true)
        #expect(coach.step == .done)
        #expect(harness.finishes.count == 0)
        await harness.complete()
        #expect(coach.step == nil)
        #expect(harness.finishes.count == 1)
    }

    @Test("마치기로 안내가 끝난 뒤 같은 상태가 또 와도 → 끝난 채이고 한 번만 알린다", .timeLimit(.minutes(1)))
    func finishesOnce() async {
        let harness = CoachHarness()
        let coach = harness.coach
        await harness.walkToDone()
        await harness.complete()
        #expect(coach.step == nil)
        #expect(!coach.isActive)
        coach.observe(markedLevel: 5, recommendedSelected: true, merged: false, completing: true)
        #expect(coach.step == nil)
        #expect(harness.finishes.count == 1)
    }

    @Test("1단계 손가락 → 카드 가운데가 아니라 첫 문장 줄(묶음 가운데 나누기 버튼을 누르지 않게)")
    func markedFingerOnFirstLine() {
        let (coach, _) = makeCoach()
        coach.setFrame(CGRect(x: 20, y: 300, width: 360, height: 200), for: .marked)
        #expect(coach.tapPoint == CGPoint(x: 200, y: 344))
    }

    @Test("2단계(울림) → 안내 카드를 별 줄 아래에 둔다. 다른 단계는 자동", .timeLimit(.minutes(1)))
    func starsTipBelow() async {
        let harness = CoachHarness()
        let coach = harness.coach
        #expect(coach.tipEdge == .auto)
        coach.tappedMarked()
        #expect(coach.tipEdge == .below)
        await harness.observe(markedLevel: 4, recommendedSelected: false, merged: false)
        #expect(coach.tipEdge == .auto)
    }

    @Test(
        "6단계(표시 없는 문장) → 펴기 전엔 펼침 줄을 여백 두고, 편 뒤엔 첫 맨 문장을 비추고 문구도 바뀐다",
        .timeLimit(.minutes(1))
    )
    func otherStepFollowsExpansion() async {
        let harness = CoachHarness()
        let coach = harness.coach
        await harness.walkToOther()
        #expect(coach.step == .other)
        let row = CGRect(x: 20, y: 600, width: 360, height: 44)
        let sentence = CGRect(x: 20, y: 300, width: 360, height: 80)
        coach.setFrame(row, for: .others)
        coach.setFrame(sentence, for: .other)
        // 바탕 없는 펼침 줄은 둘레를 띄워 비춘다(글자가 테두리에 닿지 않게).
        #expect(coach.hole == row.insetBy(dx: -ReviewCoach.rowMarginX, dy: -ReviewCoach.rowMarginY))
        #expect(coach.hole!.width > row.width)
        #expect(coach.tapPoint == CGPoint(x: 200, y: 622))
        #expect(coach.message == String(localized: .coachReviewOtherBody))
        coach.observe(
            markedLevel: 4, recommendedSelected: true, merged: false, completing: false, othersExpanded: true)
        #expect(coach.hole == sentence)
        #expect(coach.tapPoint == CGPoint(x: 200, y: 340))
        // 펼친 뒤에는 "펼쳐"를 빼고 누르기만 말한다.
        #expect(coach.message == String(localized: .coachReviewOtherBodyExpanded))
        #expect(coach.message != String(localized: .coachReviewOtherBody))
    }
}
