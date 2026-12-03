import SwiftUI
import Testing
import UIKit

@testable import DesignSystem

/// 결산 장을 시제품대로(WRAP-PROTO) 새로 둔 토큰: 진동 세기, 글자 역할, 장 색, 인생문장 카드 문장.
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
        "WRAP-PROTO V10 새 글자 역할 wrapTitle·wrapCount·wrapBarName·wrapHero·wrapHeroUnit·wrapButton → allCases에 있고 모든 역할과 글꼴이 다름. 같은 글자를 재면 wrapHero > wrapHeroUnit > wrapTitle > wrapBarName"
    )
    func wrapTextStyles() {
        let roles: [DSTextStyle] = [.wrapTitle, .wrapCount, .wrapBarName, .wrapHero, .wrapHeroUnit, .wrapButton]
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

    @Test(
        "WRAP-PROTO V11 wrap-level-1~5 → 라이트·다크 모두 #9CC5AE, #7DB396, #4F8E6D, #6FBF95, #E8D9A6, DSColor.wrapLevels 5개 같은 순서. wrapOnDark 흰색, wrapShadow 검정 투명도 0.5"
    )
    func wrapColors() {
        let tokens: [DSColorToken] = [.wrapLevel1, .wrapLevel2, .wrapLevel3, .wrapLevel4, .wrapLevel5]
        let values = [0x9CC5AE, 0x7DB396, 0x4F8E6D, 0x6FBF95, 0xE8D9A6]

        #expect(
            tokens.map(\.rawValue) == ["wrap-level-1", "wrap-level-2", "wrap-level-3", "wrap-level-4", "wrap-level-5"])
        #expect(tokens.map { Self.rgba($0.uiColor, .light).hex } == values)
        #expect(tokens.map { Self.rgba($0.uiColor, .dark).hex } == values)

        #expect(DSColor.wrapLevels.count == 5)
        #expect(DSColor.wrapLevels.map { Self.rgba(UIColor($0), .light).hex } == values)
        #expect(DSColor.wrapLevels.map { Self.rgba(UIColor($0), .dark).hex } == values)

        let onDark = Self.rgba(UIColor(DSColor.wrapOnDark), .dark)
        #expect(onDark.hex == 0xFFFFFF)
        #expect(onDark.alpha == 1)

        let shadow = Self.rgba(UIColor(DSColor.wrapShadow), .light)
        #expect(shadow.hex == 0x000000)
        #expect(abs(shadow.alpha - 0.5) < 0.01)
    }

    @Test(
        "WRAP-PROTO V12 SentenceStyle.wrapQuote → 본명조 SemiBold, 기본 크기 27, quoteHero와 글꼴이 다름"
    )
    func wrapQuoteStyle() {
        #expect(SentenceStyle.wrapQuote.serif == .semibold)
        #expect(SentenceStyle.wrapQuote.baseSize == 27)
        #expect(SentenceStyle.wrapQuote.font != SentenceStyle.quoteHero.font)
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
