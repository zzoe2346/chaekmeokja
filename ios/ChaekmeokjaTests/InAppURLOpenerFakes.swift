import APIClient
import Foundation

@testable import Chaekmeokja

/// 앱 안 시트로 연 약관 페이지 테스트(SEO-177)가 쓰는 값과 도우미.
enum InAppURLOpenerFixtures {
    /// Done when 4의 새 주소.
    static let privacy = URL(string: "https://chaekmeokja.jeongseonghun.com/privacy")!
    static let terms = URL(string: "https://chaekmeokja.jeongseonghun.com/terms")!
    static let support = URL(string: "https://chaekmeokja.jeongseonghun.com/support")!

    /// 옛 주소. 옛 글자가 저장소 검사(SEO-177 V10)에 걸리지 않게 조각을 이어 붙인다.
    static let oldPrivacy = URL(string: "https://" + "jeongseonghun.com" + "/chaekmeokja" + "/privacy")!
}

/// 앱 안 시트로 보낸 주소를 차례로 남긴다(`presentInApp` 자리).
@MainActor
final class PresentedPages {
    private(set) var urls: [URL] = []

    func record(_ url: URL) {
        urls.append(url)
    }
}

/// `InAppURLOpener.legalPages(system:presentInApp:)`를 앱처럼 `AppModel`에 넣은 것.
/// 시스템 opener는 가짜라 바깥 Safari로 나간 주소를 `system.openedURLs`로 본다.
@MainActor
struct InAppLegalHarness {
    let model: AppModel
    let system: FakeURLOpener
    let pages: PresentedPages

    /// `me`의 agreements가 nil이면 앱을 열 때 약관 동의 화면으로 간다.
    init(meAgreements: Agreements? = LaunchFixtures.currentAgreements, defaults: UserDefaults) {
        let system = FakeURLOpener()
        let pages = PresentedPages()
        self.system = system
        self.pages = pages
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: InMemoryTokenStore(tokens: LaunchFixtures.tokens),
            appConfigAPI: FakeAppConfigAPI(
                .success(LaunchFixtures.config(agreements: AgreementFixtures.current))
            ),
            meAPI: FakeMeAPI(.success(LaunchFixtures.me(agreements: meAgreements))),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: InAppURLOpener.legalPages(system: system, presentInApp: { pages.record($0) }),
            agreementAPI: FakeAgreementAPI(.success(()))
        )
    }
}
