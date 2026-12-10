import Testing

@testable import Chaekmeokja

/// 체험(예시 책 되짚어 보기)을 끝내지 않고 앱을 껐다 열면 홈 대신 체험으로 돌아간다.
@MainActor
@Suite
struct OnboardingResumeTests {
    @Test("게스트가 체험을 마치지 않고 다시 열면 → 예시 책 되짚어 보기와 코치마크가 다시 뜬다")
    func resumesUnfinishedReview() async {
        let harness = OnboardingHarness(signedIn: true)
        harness.store.sampleSessionId = "ss_sample"
        await harness.model.start()
        #expect(harness.model.state == .main)
        #expect(harness.model.presentedSession == .review(sessionId: "ss_sample"))
        #expect(harness.model.coachSessionId == "ss_sample")
    }

    @Test("체험을 이미 마쳤으면 → 다시 열어도 홈에 머문다")
    func staysHomeAfterReview() async {
        let harness = OnboardingHarness(signedIn: true)
        harness.store.sampleSessionId = "ss_sample"
        harness.store.markSeen(.review)
        await harness.model.start()
        #expect(harness.model.state == .main)
        #expect(harness.model.presentedSession == nil)
        #expect(harness.model.coachSessionId == nil)
    }

    @Test("Apple로 연결한 계정이면 → 예시 책 세션이 남아 있어도 체험으로 가지 않는다")
    func linkedAccountStaysHome() async {
        let harness = OnboardingHarness(signedIn: true, guest: false)
        harness.store.sampleSessionId = "ss_sample"
        await harness.model.start()
        #expect(harness.model.presentedSession == nil)
    }

    @Test("예시 책이 없는 게스트면 → 홈에 머문다")
    func noSampleStaysHome() async {
        let harness = OnboardingHarness(signedIn: true)
        await harness.model.start()
        #expect(harness.model.state == .main)
        #expect(harness.model.presentedSession == nil)
    }
}
