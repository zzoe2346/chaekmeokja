import CoreGraphics
import DesignSystem
import Testing

@testable import Chaekmeokja

/// 예시 책 되짚어 보기 코치마크 6단계: 사용자가 직접 해야 넘어가고, 끝나면 한 번 알린다.
@MainActor
@Suite
struct ReviewCoachTests {
    private final class FinishCounter {
        var count = 0
    }

    private func makeCoach() -> (ReviewCoach, FinishCounter) {
        let counter = FinishCounter()
        let coach = ReviewCoach(sessionId: "ss_sample", mergedHold: .zero) { counter.count += 1 }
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

    @Test("단계마다 그 동작을 하면 → 별, AI 추천, 묶기, 표시 없는 문장, 마치기 순서로 넘어가고 마치면 한 번 끝난다")
    func walksAllSteps() {
        let (coach, counter) = makeCoach()
        #expect(ReviewCoach.Step.total == 6)
        coach.tappedMarked()
        coach.observe(markedLevel: nil, recommendedSelected: true, merged: false, completing: false)
        #expect(coach.step == .stars)
        coach.observe(markedLevel: 5, recommendedSelected: false, merged: false, completing: false)
        #expect(coach.step == .ai)
        coach.observe(markedLevel: 5, recommendedSelected: true, merged: false, completing: false)
        #expect(coach.step == .merge)
        coach.observe(markedLevel: 5, recommendedSelected: true, merged: true, completing: false)
        #expect(coach.step == .other)
        // 펼치기만 해서는 넘어가지 않는다. 표시도 추천도 없는 문장을 골라야 넘어간다.
        coach.observe(
            markedLevel: 5, recommendedSelected: true, merged: true, completing: false, othersExpanded: true)
        #expect(coach.step == .other)
        coach.observe(
            markedLevel: 5, recommendedSelected: true, merged: true, completing: false, othersExpanded: true,
            otherSelected: true)
        #expect(coach.step == .done)
        #expect(counter.count == 0)
        coach.observe(markedLevel: 5, recommendedSelected: true, merged: true, completing: true)
        #expect(coach.step == nil)
        #expect(counter.count == 1)
        coach.skip()
        #expect(counter.count == 1)
    }

    @Test("어느 단계에서든 건너뛰기 → 바로 끝나고 한 번만 알린다")
    func skipFinishesOnce() {
        let (coach, counter) = makeCoach()
        coach.tappedMarked()
        coach.skip()
        #expect(coach.step == nil)
        #expect(!coach.isActive)
        coach.skip()
        #expect(counter.count == 1)
    }

    @Test("1단계 손가락 → 카드 가운데가 아니라 첫 문장 줄(묶음 가운데 나누기 버튼을 누르지 않게)")
    func markedFingerOnFirstLine() {
        let (coach, _) = makeCoach()
        coach.setFrame(CGRect(x: 20, y: 300, width: 360, height: 200), for: .marked)
        #expect(coach.tapPoint == CGPoint(x: 200, y: 344))
    }

    @Test("2단계(울림) → 안내 카드를 별 줄 아래에 둔다. 다른 단계는 자동")
    func starsTipBelow() {
        let (coach, _) = makeCoach()
        #expect(coach.tipEdge == .auto)
        coach.tappedMarked()
        #expect(coach.tipEdge == .below)
        coach.observe(markedLevel: 4, recommendedSelected: false, merged: false, completing: false)
        #expect(coach.tipEdge == .auto)
    }

    @Test("5단계(표시 없는 문장) → 펴기 전엔 펼침 줄을 여백 두고, 편 뒤엔 첫 맨 문장을 비추고 문구도 바뀐다")
    func otherStepFollowsExpansion() {
        let (coach, _) = makeCoach()
        coach.tappedMarked()
        coach.observe(markedLevel: 4, recommendedSelected: false, merged: false, completing: false)
        coach.observe(markedLevel: 4, recommendedSelected: true, merged: false, completing: false)
        coach.observe(markedLevel: 4, recommendedSelected: true, merged: true, completing: false)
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
            markedLevel: 4, recommendedSelected: true, merged: true, completing: false, othersExpanded: true)
        #expect(coach.hole == sentence)
        #expect(coach.tapPoint == CGPoint(x: 200, y: 340))
        // 펼친 뒤에는 "펼쳐"를 빼고 누르기만 말한다.
        #expect(coach.message == String(localized: .coachReviewOtherBodyExpanded))
        #expect(coach.message != String(localized: .coachReviewOtherBody))
    }

    @Test("묶으면 바로 넘어가지 않고 묶인 카드를 비춘다. 그동안 손가락은 없고 비춘 자리는 누름을 받지 않는다")
    func mergeHoldsOnMergedCard() {
        let coach = ReviewCoach(sessionId: "ss_sample", mergedHold: .seconds(60)) {}
        coach.tappedMarked()
        coach.observe(markedLevel: 3, recommendedSelected: false, merged: false, completing: false)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: false, completing: false)
        #expect(coach.step == .merge)
        coach.setFrame(CGRect(x: 16, y: 300, width: 370, height: 200), for: .marked)
        coach.observe(markedLevel: 3, recommendedSelected: true, merged: true, completing: false)
        #expect(coach.step == .merge)
        #expect(coach.showingMerged)
        #expect(coach.tapPoint == nil)
        #expect(coach.hole?.contains(CGRect(x: 16, y: 300, width: 370, height: 200)) == true)
    }
}
