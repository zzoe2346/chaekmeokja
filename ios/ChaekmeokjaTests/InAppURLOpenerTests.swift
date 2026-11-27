import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// 약관 페이지는 앱 안 시트로, 나머지 주소는 시스템으로 여는지 본다(SEO-177).
@Suite
@MainActor
struct InAppURLOpenerTests {
    @Test(
        "SEO-177 V1 가입 동의 화면의 이용약관·개인정보 처리방침 → 앱 안 시트에 /terms·/privacy, 시스템 opener 0번"
    )
    func agreementOpensLegalPagesInApp() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = InAppLegalHarness(meAgreements: nil, defaults: storage.defaults)
        await harness.model.start()
        try #require(harness.model.state == .agreement)

        // 앱 루트(RootView)처럼 AppModel이 가진 opener를 넘긴다.
        let screen = AgreementModel(appModel: harness.model, urlOpener: harness.model.urlOpener)

        screen.openTerms()
        #expect(harness.pages.urls == [InAppURLOpenerFixtures.terms])
        #expect(harness.system.openedURLs.isEmpty)

        screen.openPrivacy()
        #expect(harness.pages.urls == [InAppURLOpenerFixtures.terms, InAppURLOpenerFixtures.privacy])
        #expect(harness.system.openedURLs.isEmpty)
    }

    @Test(
        "SEO-177 V2 설정의 이용약관·개인정보 처리방침·지원 → 앱 안 시트에 차례로 셋, 시스템 0번 / 대조군: 같은 AppModel의 App Store → 시스템으로 AppStoreURL, 앱 안 그대로"
    )
    func settingsOpensLegalPagesInAppAndAppStoreOutside() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = InAppLegalHarness(defaults: storage.defaults)
        let settings = harness.model.makeSettingsModel()

        settings.openTerms()
        settings.openPrivacy()
        settings.openSupport()
        #expect(
            harness.pages.urls == [
                InAppURLOpenerFixtures.terms,
                InAppURLOpenerFixtures.privacy,
                InAppURLOpenerFixtures.support,
            ]
        )
        #expect(harness.system.openedURLs.isEmpty)

        // 대조군: App Store는 지금처럼 바깥으로 연다.
        let appStoreValue = try #require(Bundle.main.object(forInfoDictionaryKey: "AppStoreURL") as? String)
        let appStore = try #require(URL(string: appStoreValue))
        harness.model.openAppStore()
        #expect(harness.system.openedURLs == [appStore])
        #expect(harness.pages.urls.count == 3)
    }

    @Test(
        "SEO-177 V3 InAppURLOpener(inAppURLs: [/terms]) → /terms는 앱 안 / 대조군: 앱 설정 주소와 목록에 없는 /privacy는 시스템으로, 앱 안은 /terms 하나"
    )
    func routesOnlyListedURLsInApp() throws {
        let system = FakeURLOpener()
        let pages = PresentedPages()
        let opener = InAppURLOpener(
            inAppURLs: [InAppURLOpenerFixtures.terms],
            system: system,
            presentInApp: { pages.record($0) }
        )
        let appSettings = try #require(URL(string: UIApplication.openSettingsURLString))

        opener.open(InAppURLOpenerFixtures.terms)
        #expect(pages.urls == [InAppURLOpenerFixtures.terms])
        #expect(system.openedURLs.isEmpty)

        opener.open(appSettings)
        opener.open(InAppURLOpenerFixtures.privacy)
        #expect(system.openedURLs == [appSettings, InAppURLOpenerFixtures.privacy])
        #expect(pages.urls == [InAppURLOpenerFixtures.terms])
    }

    @Test(
        "SEO-177 V4 legalPages() (앱 Info.plist) → https://chaekmeokja.jeongseonghun.com/privacy·terms·support 셋 다 앱 안 / 대조군: 앱 설정 주소·App Store·옛 주소는 시스템으로"
    )
    func legalPagesUsesInfoPlistAddresses() throws {
        let system = FakeURLOpener()
        let pages = PresentedPages()
        let opener = InAppURLOpener.legalPages(system: system, presentInApp: { pages.record($0) })

        opener.open(InAppURLOpenerFixtures.privacy)
        opener.open(InAppURLOpenerFixtures.terms)
        opener.open(InAppURLOpenerFixtures.support)
        #expect(
            pages.urls == [
                InAppURLOpenerFixtures.privacy,
                InAppURLOpenerFixtures.terms,
                InAppURLOpenerFixtures.support,
            ]
        )
        #expect(system.openedURLs.isEmpty)

        // 대조군: 약관 주소가 아닌 것은 바깥으로 간다.
        let appSettings = try #require(URL(string: UIApplication.openSettingsURLString))
        let appStoreValue = try #require(Bundle.main.object(forInfoDictionaryKey: "AppStoreURL") as? String)
        let appStore = try #require(URL(string: appStoreValue))
        opener.open(appSettings)
        opener.open(appStore)
        opener.open(InAppURLOpenerFixtures.oldPrivacy)
        #expect(system.openedURLs == [appSettings, appStore, InAppURLOpenerFixtures.oldPrivacy])
        #expect(pages.urls.count == 3)
    }

    @Test(
        "SEO-177 V5 ChaekmeokjaApp.swift(주석 뺌)에 InAppURLOpener.legalPages( 1번, presentInApp: 1번 이상, \"urlOpener: SystemURLOpener(),\" 0번 / 대조군: SystemURLOpener() 1번 이상(system으로 넘김)"
    )
    func appPassesInAppOpenerToAppModel() throws {
        let app = try MovedCopy.code("Chaekmeokja/App/ChaekmeokjaApp.swift")

        #expect(MovedCopy.count(of: "InAppURLOpener.legalPages(", in: app) == 1)
        #expect(MovedCopy.count(of: "presentInApp:", in: app) >= 1)
        #expect(MovedCopy.count(of: "urlOpener: SystemURLOpener(),", in: app) == 0)

        // 대조군: 바깥으로 여는 opener는 그대로 만들어 넘긴다.
        #expect(MovedCopy.count(of: "SystemURLOpener()", in: app) >= 1)
    }
}
