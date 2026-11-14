import Foundation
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

/// 앱 번들 Info.plist의 주소 값.
enum AppLinks {
    static func url(forInfoKey key: String, in bundle: Bundle = .main) -> URL? {
        guard let text = bundle.object(forInfoDictionaryKey: key) as? String else { return nil }
        return URL(string: text)
    }

    /// `base`의 조각(`#…`)을 `fragment`로 바꾼 주소. 이미 조각이 있으면 갈아 끼운다.
    static func url(_ base: URL, fragment: String) -> URL {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return base }
        components.fragment = fragment
        return components.url ?? base
    }

    /// 개인정보 처리방침의 AI 처리와 국외 이전 절(`PrivacyURL#ai`). 키가 없으면 nil.
    static func privacyAIURL(in bundle: Bundle = .main) -> URL? {
        guard let privacy = url(forInfoKey: "PrivacyURL", in: bundle) else { return nil }
        return url(privacy, fragment: "ai")
    }
}
