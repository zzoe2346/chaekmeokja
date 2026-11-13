import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AgreementTests {
    @Test(
        "AUTH-04 V12 약관 화면에서 나이 확인 전 → 시작하기 꺼짐. 확인 뒤 시작하기 → POST /me/agreements 본문 ageConfirmed: true, 두 버전이 /app-config 값, 200 → .main"
    )
    func startsAfterAgeConfirmed() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        // 나이 확인 전
        #expect(screen.ageConfirmed == false)
        #expect(screen.canStart == false)
        await screen.start()
        #expect(harness.agreementAPI.callCount == 0)
        #expect(harness.model.state == .agreement)

        // 확인 뒤
        screen.ageConfirmed = true
        screen.termsAgreed = true
        screen.privacyAgreed = true
        screen.aiAgreed = true
        #expect(screen.canStart == true)
        await screen.start()

        #expect(
            harness.agreementAPI.sent == [Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02")]
        )
        #expect(harness.model.state == .main)
    }

    @Test(
        "AUTH-04 V13 POST /me/agreements 422 → /app-config 1번 더 받음, .agreement에 남음, POST 합 1번(저절로 다시 보내지 않음). 이어서 다시 받은 /app-config가 새 버전 \"2026-12-01\"을 줌 → 시작하기를 다시 누름 → 두 번째 POST 본문의 두 버전이 \"2026-12-01\", 200 → .main"
    )
    func refetchesConfigOn422AndWaitsForRetry() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(
            appConfigAPI: FakeAppConfigAPI(
                .success(LaunchFixtures.config(agreements: AgreementFixtures.current)),
                .success(LaunchFixtures.config(agreements: AgreementFixtures.changed))
            ),
            agreementAPI: FakeAgreementAPI(.failure(AgreementFixtures.versionMismatch), .success(())),
            defaults: storage.defaults
        )
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        try #require(harness.appConfigAPI.callCount == 1)

        screen.ageConfirmed = true
        screen.termsAgreed = true
        screen.privacyAgreed = true
        screen.aiAgreed = true
        await screen.start()

        #expect(harness.appConfigAPI.callCount == 2)
        #expect(harness.model.state == .agreement)
        #expect(harness.agreementAPI.callCount == 1)

        // 사용자가 다시 누른다
        screen.ageConfirmed = true
        screen.termsAgreed = true
        screen.privacyAgreed = true
        screen.aiAgreed = true
        await screen.start()

        let sent = harness.agreementAPI.sent
        try #require(sent.count == 2)
        #expect(sent[1].termsVersion == "2026-12-01")
        #expect(sent[1].privacyVersion == "2026-12-01")
        #expect(harness.model.state == .main)
    }

    @Test("AUTH-04 V14 이용약관·개인정보 처리방침 줄 → 연 주소가 Info.plist TermsURL·PrivacyURL과 같다")
    func opensTermsAndPrivacyFromInfoPlist() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        let termsValue = try #require(Bundle.main.object(forInfoDictionaryKey: "TermsURL") as? String)
        let privacyValue = try #require(Bundle.main.object(forInfoDictionaryKey: "PrivacyURL") as? String)
        let terms = try #require(URL(string: termsValue))
        let privacy = try #require(URL(string: privacyValue))

        screen.openTerms()
        #expect(harness.urlOpener.openedURLs == [terms])

        screen.openPrivacy()
        #expect(harness.urlOpener.openedURLs == [terms, privacy])
    }
}
