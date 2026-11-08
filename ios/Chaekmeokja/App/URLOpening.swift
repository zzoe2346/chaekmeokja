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
}
