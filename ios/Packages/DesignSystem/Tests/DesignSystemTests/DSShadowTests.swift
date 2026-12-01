import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

/// 카드 그림자(`DSShadow.card`)가 라이트에서만 보이는지 화면 모드로 풀어 본다(SEO-249).
@MainActor
@Suite
struct DSShadowTests {
    @Test(
        "SEO-249 V5 DSShadow.card 층의 색을 풀면 → 라이트(보통·대비 증가)는 알파 0보다 크고 퍼짐이나 아래 어긋남이 있는 층이 1개 이상, 다크(보통·대비 증가)는 모든 층 알파 0"
    )
    func cardShadowIsLightOnly() {
        let layers = DSShadow.card.layers
        #expect(!layers.isEmpty, "DSShadow.card 층이 없다")

        for contrast in [UIAccessibilityContrast.normal, .high] {
            let traits = Self.traits(style: .light, contrast: contrast)
            let visible = layers.filter { layer in
                Self.alpha(of: layer.color, traits: traits) > 0.001 && (layer.radius > 0 || layer.y != 0)
            }
            #expect(visible.count >= 1, "라이트 \(contrast.rawValue)에서 보이는 그림자 층이 없다")
        }

        for contrast in [UIAccessibilityContrast.normal, .high] {
            let traits = Self.traits(style: .dark, contrast: contrast)
            for (index, layer) in layers.enumerated() {
                let alpha = Self.alpha(of: layer.color, traits: traits)
                #expect(alpha <= 0.001, "다크 \(contrast.rawValue) 층 \(index) 알파 \(alpha)")
            }
        }
    }

    private static func traits(style: UIUserInterfaceStyle, contrast: UIAccessibilityContrast) -> UITraitCollection {
        UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: style),
            UITraitCollection(accessibilityContrast: contrast),
        ])
    }

    private static func alpha(of color: UIColor, traits: UITraitCollection) -> Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return Double(alpha)
    }
}
