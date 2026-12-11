import APIClient
import Testing

@testable import Chaekmeokja

/// 첫 화면 "Apple로 로그인"으로 바로 가입한 새 계정도 게스트처럼 온보딩(영상 → 예시 책)을 본다.
/// 새 계정은 약관에 한 번도 동의하지 않은 계정(`GET /me`의 agreements가 null)이다.
@MainActor
@Suite
struct AppleSignUpOnboardingTests {
    @Test("Apple로 바로 가입한 새 계정 → 약관 화면에서 동의하면 홈 위에 예시 책 영상을 띄운다")
    func newAppleAccountSeesOnboarding() async throws {
        let harness = OnboardingHarness(signedIn: false, guest: false)
        await harness.model.start()
        try await harness.model.signIn()
        #expect(harness.model.state == .agreement)
        #expect(harness.model.introSessionId == nil)
        try await harness.model.confirmAgreements()
        #expect(harness.model.state == .main)
        #expect(!harness.model.isGuest)
        #expect(harness.model.introSessionId == "ss_sample")
        #expect(harness.store.sampleBookId == "bk_sample")
        #expect(harness.store.sampleSessionId == "ss_sample")
    }

    @Test("이미 약관에 동의한 계정이 바뀐 약관에 다시 동의하면 → 온보딩 없이 홈으로 간다(대조군)")
    func existingAccountSkipsOnboarding() async throws {
        let old = Agreements(termsVersion: "old", privacyVersion: "old")
        let harness = OnboardingHarness(
            signedIn: false, guest: false,
            me: Me(id: "us_existing", agreements: old, providers: ["apple"]))
        await harness.model.start()
        try await harness.model.signIn()
        #expect(harness.model.state == .agreement)
        try await harness.model.confirmAgreements()
        #expect(harness.model.state == .main)
        #expect(harness.model.introSessionId == nil)
        #expect(harness.store.sampleBookId == nil)
    }

    @Test("새 계정이 약관 화면에서 로그아웃(취소)하면 → 다음 계정은 그 표시를 물려받지 않는다")
    func clearedOnSignOut() async throws {
        let harness = OnboardingHarness(signedIn: false, guest: false)
        await harness.model.start()
        try await harness.model.signIn()
        #expect(harness.model.startsOnboardingAfterAgreement)
        harness.model.clearSignedInData()
        #expect(!harness.model.startsOnboardingAfterAgreement)
    }

    @Test("새 계정이 체험 중에 앱을 끄고 다시 열면 → 예시 책 되짚어 보기로 돌아간다. 다른 계정은 돌아가지 않는다")
    func resumesAfterRelaunch() async throws {
        let defaults = OnboardingFixtures.defaults()
        let first = OnboardingHarness(signedIn: false, guest: false, defaults: defaults)
        await first.model.start()
        try await first.model.signIn()
        try await first.model.confirmAgreements()
        #expect(first.store.sampleUserId == "us_onboarding")

        let relaunched = OnboardingHarness(
            signedIn: true, guest: false, defaults: defaults,
            me: Me(id: "us_onboarding", agreements: LaunchFixtures.currentAgreements, providers: ["apple"]))
        await relaunched.model.start()
        #expect(relaunched.model.presentedSession == .review(sessionId: "ss_sample"))

        let other = OnboardingHarness(
            signedIn: true, guest: false, defaults: defaults,
            me: Me(id: "us_other", agreements: LaunchFixtures.currentAgreements, providers: ["apple"]))
        await other.model.start()
        #expect(other.model.presentedSession == nil)
    }
}
