import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 인생문장 금색 토큰(SEO-274). 화면 모드와 대비 증가로 풀어 본다.
@MainActor
@Suite
struct LifeGoldColorTests {
    @Test(
        "SEO-274 V5 life-gold 라이트 #E8D9A6, 다크 #D8C58A, 라이트 대비 증가 #DDC77F, 다크 대비 증가 #EADCA9. 대조군: brand-tint 라이트 #E3EEE7과 다르다"
    )
    func lifeGoldValues() {
        #expect(DSColorToken.lifeGold.rawValue == "life-gold")
        #expect(Self.hex(DSColorToken.lifeGold.uiColor, .light) == 0xE8D9A6)
        #expect(Self.hex(DSColorToken.lifeGold.uiColor, .dark) == 0xD8C58A)
        #expect(Self.hex(DSColorToken.lifeGold.uiColor, .lightIC) == 0xDDC77F)
        #expect(Self.hex(DSColorToken.lifeGold.uiColor, .darkIC) == 0xEADCA9)

        // 화면이 쓰는 DSColor 이름도 같은 값으로 풀린다.
        #expect(Self.hex(UIColor(DSColor.lifeGold), .light) == 0xE8D9A6)
        #expect(Self.hex(UIColor(DSColor.lifeGold), .dark) == 0xD8C58A)

        // 대조군
        #expect(Self.hex(DSColorToken.brandTint.uiColor, .light) == 0xE3EEE7)
    }

    @Test(
        "SEO-274 V5 life-gold-line 라이트 #C9A24A, 다크 #D4AF55, 라이트 대비 증가 #A9842E, 다크 대비 증가 #E3C46E. 대조군: life-gold 라이트와 다르다"
    )
    func lifeGoldLineValues() {
        #expect(DSColorToken.lifeGoldLine.rawValue == "life-gold-line")
        #expect(Self.hex(DSColorToken.lifeGoldLine.uiColor, .light) == 0xC9A24A)
        #expect(Self.hex(DSColorToken.lifeGoldLine.uiColor, .dark) == 0xD4AF55)
        #expect(Self.hex(DSColorToken.lifeGoldLine.uiColor, .lightIC) == 0xA9842E)
        #expect(Self.hex(DSColorToken.lifeGoldLine.uiColor, .darkIC) == 0xE3C46E)

        #expect(Self.hex(UIColor(DSColor.lifeGoldLine), .light) == 0xC9A24A)
        #expect(Self.hex(UIColor(DSColor.lifeGoldLine), .darkIC) == 0xE3C46E)

        // 대조군
        #expect(Self.hex(DSColorToken.lifeGoldLine.uiColor, .light) != Self.hex(DSColorToken.lifeGold.uiColor, .light))
    }

    /// 화면 모드·대비로 풀어 `0xRRGGBB`로.
    private static func hex(_ color: UIColor, _ theme: Theme) -> Int {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.resolvedColor(with: theme.traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let channel = { (value: CGFloat) in Int((value * 255).rounded()) }
        return channel(red) << 16 | channel(green) << 8 | channel(blue)
    }
}

private enum Theme {
    case light
    case dark
    case lightIC
    case darkIC

    var traits: UITraitCollection {
        let style: UIUserInterfaceStyle = (self == .light || self == .lightIC) ? .light : .dark
        let contrast: UIAccessibilityContrast = (self == .lightIC || self == .darkIC) ? .high : .normal
        return UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: style),
            UITraitCollection(accessibilityContrast: contrast),
        ])
    }
}
