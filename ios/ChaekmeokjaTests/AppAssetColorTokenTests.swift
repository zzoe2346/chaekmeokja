import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

/// 앱 에셋(`Chaekmeokja/Resources/Assets.xcassets`)을 쓰는 색 토큰은 앱 번들에서만 풀리니 앱 테스트에서 값을 본다(SEO-160).
@MainActor
@Suite
struct AppAssetColorTokenTests {
    @Test(
        "SEO-160 V7 DSColor.launchBackground를 라이트·다크로 풀면 → 라이트 #F3F3EE(243,243,238,1), 다크 #0F1210(15,18,16,1)(서재 바탕 bg와 같음). 로그인 로고 바탕 DSColor.brand → 라이트 #2E6B4F(46,107,79,1) 채널 1 안쪽, 다크 #6FBF95(111,191,149,1)"
    )
    func appAssetColorValues() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)

        Self.expect(DSColor.launchBackground, traits: light, rgba: (243, 243, 238, 1), "launchBackground 라이트")
        Self.expect(DSColor.launchBackground, traits: dark, rgba: (15, 18, 16, 1), "launchBackground 다크")
        Self.expect(DSColor.brand, traits: light, rgba: (46, 107, 79, 1), "brand 라이트")
        Self.expect(DSColor.brand, traits: dark, rgba: (111, 191, 149, 1), "brand 다크")
    }

    /// `color`를 `traits`로 풀어 0~255 RGB와 0~1 알파를 비교한다(채널마다 1 안쪽).
    private static func expect(
        _ color: Color, traits: UITraitCollection, rgba expected: (Double, Double, Double, Double), _ label: String
    ) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        let resolved = UIColor(color).resolvedColor(with: traits)
        let converted = resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        #expect(converted, "\(label)를 RGB로 풀지 못했다")
        let actual = (Double(red) * 255, Double(green) * 255, Double(blue) * 255, Double(alpha))
        let close =
            abs(actual.0 - expected.0) <= 1 && abs(actual.1 - expected.1) <= 1 && abs(actual.2 - expected.2) <= 1
            && abs(actual.3 - expected.3) <= 0.01
        #expect(close, "\(label): \(actual), 기대 \(expected)")
    }
}
