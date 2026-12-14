import Testing

@testable import Chaekmeokja

/// 예시 책 체험 안내 중에는 건너뛰기와 닫기가 없다. 예시 책을 불러오지 못했을 때만 닫고 나갈 수 있다.
@MainActor
@Suite
struct ReviewCoachCloseTests {
    @Test(
        "안내 중이고 예시 책을 불러왔으면 → 일곱 단계 모두 닫기 없음. 대조군: 안내가 끝나면 닫기 있음",
        .timeLimit(.minutes(1))
    )
    func noCloseWhileCoaching() async {
        let harness = CoachHarness()
        let coach = harness.coach
        #expect(coach.step == .marked)
        #expect(!coach.allowsClose(loaded: true))
        coach.tappedMarked()
        #expect(coach.step == .stars)
        #expect(!coach.allowsClose(loaded: true))
        await harness.observe(markedLevel: 4, recommendedSelected: false, merged: false)
        #expect(coach.step == .ai)
        #expect(!coach.allowsClose(loaded: true))
        await harness.observe(markedLevel: 4, recommendedSelected: true, merged: false)
        #expect(coach.step == .merge)
        #expect(!coach.allowsClose(loaded: true))
        await harness.observe(markedLevel: 4, recommendedSelected: true, merged: true)
        #expect(coach.step == .split)
        #expect(!coach.allowsClose(loaded: true))
        await harness.observe(markedLevel: 4, recommendedSelected: true, merged: false)
        #expect(coach.step == .other)
        #expect(!coach.allowsClose(loaded: true))
        await harness.observe(
            markedLevel: 4, recommendedSelected: true, merged: false, othersExpanded: true, otherSelected: true)
        #expect(coach.step == .done)
        #expect(!coach.allowsClose(loaded: true))

        // 대조군: 안내가 끝난 뒤.
        await harness.complete()
        #expect(coach.step == nil)
        #expect(coach.allowsClose(loaded: true))
    }

    @Test("안내 중인데 예시 책 불러오기에 실패했으면 → 닫기 있음. 대조군: 같은 단계에서 불러왔으면 닫기 없음")
    func closeOnlyWhenLoadFailed() {
        let harness = CoachHarness()
        let coach = harness.coach
        #expect(coach.isActive)
        #expect(coach.allowsClose(loaded: false))
        #expect(!coach.allowsClose(loaded: true))
        coach.tappedMarked()
        #expect(coach.allowsClose(loaded: false))
        #expect(!coach.allowsClose(loaded: true))
    }

    @Test("ReviewCoach.swift 코드 → skip() 선언 0개. 대조군: 같은 읽기로 tappedMarked() 선언 1개 이상")
    func skipIsGone() throws {
        let code = try MovedCopy.code("Chaekmeokja/Features/Onboarding/ReviewCoach.swift")
        #expect(MovedCopy.count(of: "func skip(", in: code) == 0)
        #expect(MovedCopy.count(of: "func tappedMarked(", in: code) >= 1)
    }
}
