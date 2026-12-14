import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 홈 체험 카드: 예시 책을 만든 계정에서 ✕로 닫기 전까지 보이고, 누르면 예시 책 되짚어 보기가 연습 자리로 열린다.
@MainActor
@Suite
struct TryCardTests {
    /// 앱을 다시 연 계정 하나. 기기에 예시 책과 체험을 끝낸 표시가 남아 있다(`sample`이 false면 예시 책이 없다).
    private func relaunched(
        defaults: UserDefaults = OnboardingFixtures.defaults(), guest: Bool = true, me: Me? = nil,
        sample: Bool = true, sampleUserId: String? = nil
    ) async -> OnboardingHarness {
        let harness = OnboardingHarness(signedIn: true, guest: guest, defaults: defaults, me: me)
        if sample {
            harness.store.sampleBookId = "bk_sample"
            harness.store.sampleSessionId = "ss_sample"
            harness.store.sampleUserId = sampleUserId
            harness.store.markSeen(.review)
        }
        await harness.model.start()
        harness.model.refreshTryCard()
        return harness
    }

    private func appleMe(_ id: String) -> Me {
        Me(id: id, agreements: LaunchFixtures.currentAgreements, providers: ["apple"])
    }

    @Test("게스트로 시작해 예시 책 체험(안내)을 끝낸 뒤 → 홈 체험 카드가 보인다")
    func shownAfterFinishingCoach() async throws {
        let harness = OnboardingHarness(signedIn: false)
        await harness.model.start()
        try await harness.model.startAsGuest()
        harness.model.finishIntro()
        harness.model.finishReviewCoach()
        harness.model.refreshTryCard()
        #expect(harness.model.showsTryCard)
        #expect(!harness.store.tryCardDismissed)
    }

    @Test("예시 책을 만든 게스트가 앱을 다시 열면 → 체험 카드가 보인다. 대조군: 예시 책이 없는 게스트는 안 보인다")
    func shownForGuestWithSample() async {
        let withSample = await relaunched()
        #expect(withSample.model.showsTryCard)

        let withoutSample = await relaunched(sample: false)
        #expect(!withoutSample.model.showsTryCard)
    }

    @Test(
        "Apple로 바로 가입해 예시 책을 만든 계정 → 체험 카드가 보인다. 대조군: 같은 기기의 다른 Apple 계정과, 예시 책을 만든 계정 표시가 없는 Apple 계정은 안 보인다"
    )
    func shownOnlyForSampleOwner() async {
        let owner = await relaunched(guest: false, me: appleMe("us_onboarding"), sampleUserId: "us_onboarding")
        #expect(owner.model.showsTryCard)

        let other = await relaunched(guest: false, me: appleMe("us_other"), sampleUserId: "us_onboarding")
        #expect(!other.model.showsTryCard)

        let linked = await relaunched(guest: false, me: appleMe("us_onboarding"))
        #expect(!linked.model.showsTryCard)
    }

    @Test(
        "체험 카드를 ✕로 닫으면 → 안 보이고, 닫음이 기기에 남아 새 AppModel로 다시 시작해도 안 보인다. 대조군: 닫기 전에는 보인다"
    )
    func dismissPersistsOnDevice() async {
        let defaults = OnboardingFixtures.defaults()
        let first = await relaunched(defaults: defaults)
        #expect(first.model.showsTryCard)
        #expect(!OnboardingStore(defaults: defaults).tryCardDismissed)

        first.model.dismissTryCard()
        #expect(!first.model.showsTryCard)
        #expect(OnboardingStore(defaults: defaults).tryCardDismissed)

        let second = await relaunched(defaults: defaults)
        #expect(!second.model.showsTryCard)
    }

    @Test("닫은 표시가 남은 기기에서 OnboardingStore.resetAll() → 닫은 표시가 지워진다. 대조군: 지우기 전에는 true")
    func resetAllRevivesCard() {
        let store = OnboardingStore(defaults: OnboardingFixtures.defaults())
        store.tryCardDismissed = true
        #expect(store.tryCardDismissed)

        store.resetAll()

        #expect(!store.tryCardDismissed)
    }

    @Test("카드를 닫은 기기에서 새 게스트로 처음부터 시작해 체험을 끝내면 → 체험 카드가 다시 보인다")
    func newGuestSeesCardAgain() async throws {
        let defaults = OnboardingFixtures.defaults()
        OnboardingStore(defaults: defaults).tryCardDismissed = true

        let harness = OnboardingHarness(signedIn: false, defaults: defaults)
        await harness.model.start()
        try await harness.model.startAsGuest()
        harness.model.finishIntro()
        harness.model.finishReviewCoach()
        harness.model.refreshTryCard()

        #expect(harness.model.showsTryCard)
    }

    @Test(
        "체험 카드를 누르면 → 예시 책 되짚어 보기가 안내 없이 연습 자리로 열린다. 대조군: 온보딩에서 연 예시 책 체험은 안내가 있고 연습 자리가 아니다"
    )
    func cardOpensPracticeWithoutCoach() async throws {
        let harness = await relaunched()
        #expect(harness.model.presentedSession == nil)

        harness.model.openSamplePractice()

        #expect(harness.model.presentedSession == .review(sessionId: "ss_sample"))
        #expect(harness.model.reviewCoach(sessionId: "ss_sample") == nil)
        #expect(harness.model.isSamplePractice(sessionId: "ss_sample"))
        #expect(!harness.model.isSamplePractice(sessionId: "ss_other"))

        // 대조군
        let onboarding = OnboardingHarness(signedIn: false)
        await onboarding.model.start()
        try await onboarding.model.startAsGuest()
        onboarding.model.finishIntro()
        #expect(onboarding.model.presentedSession == .review(sessionId: "ss_sample"))
        #expect(onboarding.model.reviewCoach(sessionId: "ss_sample") != nil)
        #expect(!onboarding.model.isSamplePractice(sessionId: "ss_sample"))
    }
}
