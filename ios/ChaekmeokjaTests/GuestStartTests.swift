import Testing

@testable import Chaekmeokja

/// 첫 화면 "시작하기": 게스트를 만들고 예시 책 영상으로 간다. 약관은 처음 찍기 직전에 받는다.
@MainActor
@Suite
struct GuestStartTests {
    @Test("시작하기 → 게스트 하나를 만들고 홈 위에 예시 책 영상을 띄운다")
    func startsGuestWithSample() async throws {
        let harness = OnboardingHarness(signedIn: false)
        await harness.model.start()
        #expect(harness.model.state == .signIn)
        try await harness.model.startAsGuest()
        #expect(harness.authAPI.guestCallCount == 1)
        #expect(harness.model.state == .main)
        #expect(harness.model.isGuest)
        #expect(harness.model.introSessionId == "ss_sample")
        #expect(harness.store.sampleBookId == "bk_sample")
        #expect(harness.store.sampleSessionId == "ss_sample")
    }

    @Test("영상을 마치면 → 같은 화면에서 예시 책 되짚어 보기와 코치마크로 바뀐다")
    func introLeadsToReview() async throws {
        let harness = OnboardingHarness(signedIn: false)
        await harness.model.start()
        try await harness.model.startAsGuest()
        harness.model.finishIntro()
        #expect(harness.model.introSessionId == nil)
        #expect(harness.model.presentedSession == .review(sessionId: "ss_sample"))
        #expect(harness.model.reviewCoach(sessionId: "ss_sample") != nil)
        #expect(harness.model.reviewCoach(sessionId: "ss_other") == nil)
    }

    @Test("같은 앱 실행에서 앞 계정이 홈 안내 2/2까지 봤어도 → 새 게스트는 홈 안내 1/2부터 본다")
    func newGuestRestartsHomeTips() async throws {
        let harness = OnboardingHarness(signedIn: false)
        await harness.model.start()
        harness.model.tabTips.homeStep = 1
        harness.model.tabTips.shelfStep = 1
        try await harness.model.startAsGuest()
        #expect(harness.model.tabTips.homeStep == 0)
        #expect(harness.model.tabTips.shelfStep == 0)
    }

    @Test("게스트가 처음 찍으려 하면 → 약관 시트를 띄우고 찍기를 미룬다. 동의한 뒤에는 바로 찍는다")
    func agreementBeforeFirstCapture() async throws {
        let harness = OnboardingHarness(signedIn: false)
        await harness.model.start()
        try await harness.model.startAsGuest()
        var opened = 0
        #expect(!harness.model.requireAgreementBeforeCapture { opened += 1 })
        #expect(harness.model.isCaptureAgreementPresented)
        try await harness.model.confirmAgreementsBeforeCapture()
        #expect(!harness.model.isCaptureAgreementPresented)
        harness.model.captureAgreementDismissed()
        #expect(opened == 1)
        #expect(harness.model.requireAgreementBeforeCapture { opened += 1 })
    }

    @Test("약관 시트를 취소하면 → 미룬 찍기를 열지 않는다")
    func cancelDropsCapture() async throws {
        let harness = OnboardingHarness(signedIn: false)
        await harness.model.start()
        try await harness.model.startAsGuest()
        var opened = 0
        _ = harness.model.requireAgreementBeforeCapture { opened += 1 }
        harness.model.cancelCaptureAgreement()
        harness.model.captureAgreementDismissed()
        #expect(opened == 0)
        #expect(harness.model.needsAgreementBeforeCapture)
    }
}
