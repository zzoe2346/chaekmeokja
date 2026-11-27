import Foundation
import SafariServices
import UIKit

/// 바깥 주소(앱 스토어, 약관 페이지) 열기. 테스트는 가짜를 쓴다.
@MainActor
protocol URLOpening {
    func open(_ url: URL)
}

/// 시스템으로 연다.
struct SystemURLOpener: URLOpening {
    func open(_ url: URL) {
        UIApplication.shared.open(url)
    }
}

/// 정해 둔 주소(약관 페이지)는 앱 안에서, 나머지는 `system`으로 연다.
///
/// 화면 모델은 주소를 고르기만 하고, 어디서 열지는 앱이 넣은 이것이 정한다.
@MainActor
struct InAppURLOpener: URLOpening {
    private let inAppURLs: Set<URL>
    private let system: any URLOpening
    private let presentInApp: @MainActor (URL) -> Void

    init(inAppURLs: Set<URL>, system: any URLOpening, presentInApp: @escaping @MainActor (URL) -> Void) {
        self.inAppURLs = inAppURLs
        self.system = system
        self.presentInApp = presentInApp
    }

    /// bundle Info.plist의 TermsURL·PrivacyURL·SupportURL을 앱 안 주소로 쓴다.
    static func legalPages(
        in bundle: Bundle = .main,
        system: any URLOpening,
        presentInApp: @escaping @MainActor (URL) -> Void
    ) -> InAppURLOpener {
        let urls = ["TermsURL", "PrivacyURL", "SupportURL"].compactMap { AppLinks.url(forInfoKey: $0, in: bundle) }
        return InAppURLOpener(inAppURLs: Set(urls), system: system, presentInApp: presentInApp)
    }

    func open(_ url: URL) {
        if inAppURLs.contains(url) {
            presentInApp(url)
        } else {
            system.open(url)
        }
    }
}

/// 맨 위 화면 위에 `SFSafariViewController`를 시트로 띄운다.
///
/// 설정처럼 이미 시트로 뜬 화면에서도 열려야 해서 SwiftUI `.sheet` 대신 맨 위 뷰 컨트롤러에서 띄운다.
enum SafariSheet {
    static func present(_ url: URL) {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        // 띄울 화면이 없으면(장면 전환 중 등) 아무 일도 안 일어나지 않게 시스템으로 연다.
        guard var top = scene?.keyWindow?.rootViewController else {
            UIApplication.shared.open(url)
            return
        }
        while let presented = top.presentedViewController {
            top = presented
        }
        let safari = SFSafariViewController(url: url)
        safari.modalPresentationStyle = .pageSheet
        top.present(safari, animated: true)
    }
}

/// 앱 번들 Info.plist의 주소 값.
enum AppLinks {
    static func url(forInfoKey key: String, in bundle: Bundle = .main) -> URL? {
        guard let text = bundle.object(forInfoDictionaryKey: key) as? String else { return nil }
        return URL(string: text)
    }
}
