import SwiftUI
import Testing
import UIKit

@testable import DesignSystem

/// 한 장 결산(WRAP-PROTO) 토큰: 진동 세기, 글자 역할, 검은 머리 위 글자색.
@MainActor
@Suite
struct WrapTokensTests {
    @Test(
        "WRAP-PROTO V9 DSHaptic.level 1~5 → light 0.56, medium 0.67, medium 0.78, heavy 0.89, heavy 1. 대조군: level 3과 4는 다름"
    )
    func hapticLevels() {
        #expect(DSHaptic.level(1) == .impact(weight: .light, intensity: 0.56))
        #expect(DSHaptic.level(2) == .impact(weight: .medium, intensity: 0.67))
        #expect(DSHaptic.level(3) == .impact(weight: .medium, intensity: 0.78))
        #expect(DSHaptic.level(4) == .impact(weight: .heavy, intensity: 0.89))
        #expect(DSHaptic.level(5) == .impact(weight: .heavy, intensity: 1))

        // 대조군
        #expect(DSHaptic.level(3) != DSHaptic.level(4))
    }

    @Test(
        "WRAP-PROTO V10 결산 글자 역할 wrapTitle·wrapBarName·wrapHero·wrapHeroUnit → allCases에 있고 모든 역할과 글꼴이 다름. 같은 글자를 재면 wrapHero > wrapHeroUnit > wrapTitle > wrapBarName"
    )
    func wrapTextStyles() {
        let roles: [DSTextStyle] = [.wrapTitle, .wrapBarName, .wrapHero, .wrapHeroUnit]
        for role in roles {
            #expect(DSTextStyle.allCases.contains(role), "\(role)")
        }

        let all = DSTextStyle.allCases
        for (index, role) in all.enumerated() {
            for other in all[(index + 1)...] {
                #expect(role.font != other.font, "\(role)와 \(other) 글꼴이 같다")
            }
        }

        let hero = Self.height(.wrapHero)
        let unit = Self.height(.wrapHeroUnit)
        let title = Self.height(.wrapTitle)
        let barName = Self.height(.wrapBarName)
        #expect(hero > unit, "\(hero) \(unit)")
        #expect(unit > title, "\(unit) \(title)")
        #expect(title > barName, "\(title) \(barName)")
    }

    @Test("WRAP-PROTO V11 wrapOnDark → 다크에서도 흰색, 불투명")
    func wrapColors() {
        let onDark = Self.rgba(UIColor(DSColor.wrapOnDark), .dark)
        #expect(onDark.hex == 0xFFFFFF)
        #expect(onDark.alpha == 1)
    }

    // MARK: - 도우미

    private static func height(_ style: DSTextStyle) -> CGFloat {
        UIHostingController(rootView: Text("8").dsTextStyle(style))
            .sizeThatFits(in: CGSize(width: 1000, height: CGFloat.greatestFiniteMagnitude)).height
    }

    /// 화면 모드로 풀어 `0xRRGGBB`와 투명도로.
    private static func rgba(_ color: UIColor, _ style: UIUserInterfaceStyle) -> (hex: Int, alpha: CGFloat) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let channel = { (value: CGFloat) in Int((value * 255).rounded()) }
        return (channel(red) << 16 | channel(green) << 8 | channel(blue), alpha)
    }
}
