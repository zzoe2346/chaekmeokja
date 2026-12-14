import CoreGraphics
import Testing

@testable import Chaekmeokja

/// 예시 책 체험 안내의 나누기 단계: 묶기 바로 뒤에 오고, 묶인 것이 다시 나뉘면 넘어간다.
@MainActor
@Suite
struct ReviewCoachSplitTests {
    @Test("체험 안내 단계 → 7개이고 표시한 문장, 별, AI 추천, 묶기, 나누기, 표시 안 한 문장, 마치기 순서")
    func sevenStepsInOrder() {
        #expect(ReviewCoach.Step.allCases == [.marked, .stars, .ai, .merge, .split, .other, .done])
        #expect(ReviewCoach.Step.total == 7)
        #expect(ReviewCoach.Step.split.number == 5)
    }

    @Test(
        "묶기 단계에서 묶으면 → 나누기 단계. 묶인 채로는 다른 상태가 바뀌어도 머물고, 다시 나뉘면(merged false) 표시 안 한 문장 단계",
        .timeLimit(.minutes(1))
    )
    func splitAdvancesWhenUnmerged() async {
        let harness = CoachHarness()
        let coach = harness.coach
        await harness.walkToMerge()
        #expect(coach.step == .merge)

        await harness.observe(markedLevel: 4, recommendedSelected: true, merged: true)
        #expect(coach.step == .split)

        // 묶인 채로는 넘어가지 않는다. 표시 안 한 문장을 골라도 그대로다.
        let shown = harness.gate.shownCount
        coach.observe(
            markedLevel: 4, recommendedSelected: true, merged: true, completing: false, othersExpanded: true,
            otherSelected: true)
        #expect(coach.step == .split)
        #expect(!coach.isShowingResult)
        #expect(harness.gate.shownCount == shown)

        await harness.observe(markedLevel: 4, recommendedSelected: true, merged: false)
        #expect(coach.step == .other)
    }

    @Test(
        "나누기 단계 → 묶인 카드 전체를 비추고, 손가락은 나누기 버튼 안 왼쪽 절반(가위 쪽)을 가리킨다. 대조군: 묶기 단계 손가락은 묶기 버튼 한가운데",
        .timeLimit(.minutes(1))
    )
    func splitFingerOnScissorsSide() async throws {
        let harness = CoachHarness()
        let coach = harness.coach
        await harness.walkToMerge()

        // 대조군: 묶기 단계는 버튼 한가운데.
        coach.setFrame(CGRect(x: 150, y: 400, width: 100, height: 36), for: .merge)
        #expect(coach.tapPoint == CGPoint(x: 200, y: 418))

        await harness.observe(markedLevel: 4, recommendedSelected: true, merged: true)
        #expect(coach.step == .split)
        // 묶인 카드(표시한 문장이 든 카드)와 그 안의 나누기 버튼. 버튼 가운데는 카드 가운데와 같은 x다.
        let card = CGRect(x: 20, y: 300, width: 360, height: 200)
        let cut = CGRect(x: 150, y: 380, width: 100, height: 36)
        coach.setFrame(card, for: .marked)
        coach.setFrame(cut, for: .cut)

        #expect(coach.hole == card)
        let point = try #require(coach.tapPoint)
        #expect(point.x > cut.minX)
        #expect(point.x < cut.midX)
        #expect(point.y > cut.minY)
        #expect(point.y < cut.maxY)
    }
}
