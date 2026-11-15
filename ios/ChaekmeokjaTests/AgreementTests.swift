import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AgreementTests {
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
