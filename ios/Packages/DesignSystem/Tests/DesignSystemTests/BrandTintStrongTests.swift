import DesignSystem
import Testing
import UIKit

/// 오늘의 문장 카드 면 `brandTintStrong`(SEO-256). `brandTint`보다 한 단계 진하다.
@MainActor
@Suite
struct BrandTintStrongTests {
    @Test(
        "SEO-256 V6 brandTintStrong 라이트 → #CFE3D6, 다크 → #24412F. 대조군: brandTint 라이트 #E3EEE7과 다르다"
    )
    func values() {
        let light = Self.hex(DSColorToken.brandTintStrong, style: .light)
        let dark = Self.hex(DSColorToken.brandTintStrong, style: .dark)

        #expect(light == 0xCFE3D6)
        #expect(dark == 0x24412F)
        // 대조군
        #expect(Self.hex(DSColorToken.brandTint, style: .light) == 0xE3EEE7)
        #expect(light != Self.hex(DSColorToken.brandTint, style: .light))
    }

    /// 화면 모드로 풀어 `0xRRGGBB`로.
    private static func hex(_ token: DSColorToken, style: UIUserInterfaceStyle) -> Int {
        let traits = UITraitCollection(userInterfaceStyle: style)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        token.uiColor.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let channel = { (value: CGFloat) in Int((value * 255).rounded()) }
        return channel(red) << 16 | channel(green) << 8 | channel(blue)
    }
}
