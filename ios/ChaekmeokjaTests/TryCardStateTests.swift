import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 홈 체험 카드와 연습 자리의 남은 값: 안내와 함께 연 체험은 연습 자리가 아니고, 로그아웃하면 카드가 사라진다.
@MainActor
@Suite
struct TryCardStateTests {
    /// 앱을 다시 연 게스트. 기기에 예시 책과 체험을 끝낸 표시가 남아 있다.
    private func relaunched() async -> OnboardingHarness {
        let harness = OnboardingHarness(signedIn: true)
        harness.store.sampleBookId = "bk_sample"
        harness.store.sampleSessionId = "ss_sample"
        harness.store.markSeen(.review)
        await harness.model.start()
        harness.model.refreshTryCard()
        return harness
    }

    @Test(
        "체험 카드로 연습 자리를 열고 closeSession 없이 값이 남은 채 같은 세션이 안내와 함께 열리면 → 안내가 있고 연습 자리가 아니다. 대조군: 안내가 정해지기 전에는 연습 자리다"
    )
    func coachedSampleIsNotPracticeEvenWithLeftover() async {
        let harness = await relaunched()
        harness.model.openSamplePractice()
        #expect(harness.model.isSamplePractice(sessionId: "ss_sample"))

        harness.model.coachSessionId = "ss_sample"

        #expect(harness.model.reviewCoach(sessionId: "ss_sample") != nil)
        #expect(!harness.model.isSamplePractice(sessionId: "ss_sample"))
    }

    @Test("체험 카드가 보이는 계정에서 clearSignedInData()(로그아웃) → 체험 카드가 안 보인다. 대조군: 그 전에는 보인다")
    func signOutHidesTryCard() async {
        let harness = await relaunched()
        #expect(harness.model.showsTryCard)

        harness.model.clearSignedInData()

        #expect(!harness.model.showsTryCard)
    }

    @Test("연습 자리를 연 채 clearSignedInData()(로그아웃) → 그 세션은 연습 자리가 아니다. 대조군: 그 전에는 연습 자리다")
    func signOutForgetsPractice() async {
        let harness = await relaunched()
        harness.model.openSamplePractice()
        #expect(harness.model.isSamplePractice(sessionId: "ss_sample"))

        harness.model.clearSignedInData()

        #expect(!harness.model.isSamplePractice(sessionId: "ss_sample"))
    }
}
