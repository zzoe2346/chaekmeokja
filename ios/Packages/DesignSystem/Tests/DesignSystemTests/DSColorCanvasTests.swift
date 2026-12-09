import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

/// 색 토큰이 캔버스(sot.css) 값인지 화면 모드·대비 설정으로 풀어 본다(SEO-249).
@MainActor
@Suite
struct DSColorCanvasTests {
    @Test(
        "SEO-249 V1 라이트 보통으로 풀면(회색은 초록기를 뺀 값) → bg #F4F2F0, surface #FFFFFF, surface-sunken #EAE8E5, separator #DCDAD7, ink #1F1D1B, ink-secondary #555451, ink-tertiary #696866, control-off #92908D, brand-tint #E3EEE7. 대조군: 시스템 회색 바탕 #F2F2F7은 bg와 다르다"
    )
    func lightCanvasValues() {
        let cases: [(token: DSColorToken, expected: RGBA)] = [
            (.bg, RGBA(hex: 0xF4F2F0)),
            (.surface, RGBA(hex: 0xFFFFFF)),
            (.surfaceSunken, RGBA(hex: 0xEAE8E5)),
            (.separator, RGBA(hex: 0xDCDAD7)),
            (.ink, RGBA(hex: 0x1F1D1B)),
            (.inkSecondary, RGBA(hex: 0x555451)),
            (.inkTertiary, RGBA(hex: 0x696866)),
            (.controlOff, RGBA(hex: 0x92908D)),
            (.brandTint, RGBA(hex: 0xE3EEE7)),
        ]
        for item in cases {
            let actual = RGBA(item.token.uiColor.resolvedColor(with: Theme.light.traits))
            #expect(
                Self.isClose(actual, item.expected), "\(item.token.rawValue) light: \(actual), 기대 \(item.expected)")
        }

        // 화면이 쓰는 DSColor 이름도 같은 값으로 풀린다.
        let bg = RGBA(UIColor(DSColor.bg).resolvedColor(with: Theme.light.traits))
        let surface = RGBA(UIColor(DSColor.surface).resolvedColor(with: Theme.light.traits))
        #expect(Self.isClose(bg, RGBA(hex: 0xF4F2F0)), "DSColor.bg light: \(bg)")
        #expect(Self.isClose(surface, RGBA(hex: 0xFFFFFF)), "DSColor.surface light: \(surface)")

        // 대조군: 같은 비교가 시스템 회색 바탕(#F2F2F7)을 캔버스 바탕과 다르다고 본다.
        #expect(!Self.isClose(RGBA(hex: 0xF2F2F7), RGBA(hex: 0xF4F2F0)))
    }

    @Test(
        "SEO-249 V2 다크 보통으로 풀면 → bg #0F1210, surface #1A1E1B, surface-sunken #252A26, separator #2E332F, ink #ECEFEA, ink-secondary #B3BAB4, ink-tertiary #8E958F, brand #6FBF95, brand-tint #1D3327, control-off #6E756F"
    )
    func darkCanvasValues() {
        let cases: [(token: DSColorToken, expected: RGBA)] = [
            (.bg, RGBA(hex: 0x0F1210)),
            (.surface, RGBA(hex: 0x1A1E1B)),
            (.surfaceSunken, RGBA(hex: 0x252A26)),
            (.separator, RGBA(hex: 0x2E332F)),
            (.ink, RGBA(hex: 0xECEFEA)),
            (.inkSecondary, RGBA(hex: 0xB3BAB4)),
            (.inkTertiary, RGBA(hex: 0x8E958F)),
            (.brand, RGBA(hex: 0x6FBF95)),
            (.brandTint, RGBA(hex: 0x1D3327)),
            (.controlOff, RGBA(hex: 0x6E756F)),
        ]
        for item in cases {
            let actual = RGBA(item.token.uiColor.resolvedColor(with: Theme.dark.traits))
            #expect(
                Self.isClose(actual, item.expected), "\(item.token.rawValue) dark: \(actual), 기대 \(item.expected)")
        }

        let bg = RGBA(UIColor(DSColor.bg).resolvedColor(with: Theme.dark.traits))
        #expect(Self.isClose(bg, RGBA(hex: 0x0F1210)), "DSColor.bg dark: \(bg)")
    }

    @Test(
        "SEO-249 V3 대비 증가로 풀면 → ink-secondary·ink-tertiary·separator가 라이트에서는 보통보다 어둡고(휘도 작음) 다크에서는 보통보다 밝다(휘도 큼). 대조군: 라이트 보통 ink-secondary는 다크 보통보다 어둡다"
    )
    func increasedContrastIsStronger() {
        for token in [DSColorToken.inkSecondary, .inkTertiary, .separator] {
            let light = Self.luminance(of: token, theme: .light)
            let lightIC = Self.luminance(of: token, theme: .lightIC)
            let dark = Self.luminance(of: token, theme: .dark)
            let darkIC = Self.luminance(of: token, theme: .darkIC)
            #expect(lightIC < light, "\(token.rawValue) light-ic 휘도 \(lightIC), light \(light)")
            #expect(darkIC > dark, "\(token.rawValue) dark-ic 휘도 \(darkIC), dark \(dark)")
        }

        // 대조군: 같은 휘도 셈이 라이트·다크 차이를 본다.
        #expect(Self.luminance(of: .inkSecondary, theme: .light) < Self.luminance(of: .inkSecondary, theme: .dark))
    }

    @Test(
        "SEO-249 V4 ink-secondary·ink-tertiary를 4테마(라이트·다크 × 보통·대비 증가)의 surface와 bg 위에 놓으면 → 대비 모두 4.5:1 이상. 대조군: #8C928D는 #FFFFFF 위에서 4.5:1 미만"
    )
    func secondaryInksContrast() {
        for theme in Theme.allCases {
            for ink in [DSColorToken.inkSecondary, .inkTertiary] {
                for background in [DSColorToken.surface, .bg] {
                    let ratio = Self.contrast(of: ink.uiColor, on: background.uiColor, theme: theme)
                    #expect(
                        ratio >= 4.5, "\(ink.rawValue) on \(background.rawValue) \(theme.rawValue) 대비 \(ratio)")
                }
            }
        }

        // 대조군: 같은 대비 셈이 흐린 회색을 4.5 미만으로 본다.
        let weak = UIColor(red: 0x8C / 255, green: 0x92 / 255, blue: 0x8D / 255, alpha: 1)
        #expect(Self.contrast(of: weak, on: .white, theme: .light) < 4.5)
    }

    // MARK: - 도우미

    /// 채널마다 255 기준 1 안쪽, 알파 0.01 안쪽.
    private static func isClose(_ actual: RGBA, _ expected: RGBA) -> Bool {
        abs(actual.red - expected.red) * 255 <= 1 && abs(actual.green - expected.green) * 255 <= 1
            && abs(actual.blue - expected.blue) * 255 <= 1 && abs(actual.alpha - expected.alpha) <= 0.01
    }

    /// 같은 테마의 bg 위에 놓은 색의 휘도. 반투명 토큰도 보이는 색으로 비교한다.
    private static func luminance(of token: DSColorToken, theme: Theme) -> Double {
        let back = RGBA(DSColorToken.bg.uiColor.resolvedColor(with: theme.traits))
        return RGBA(token.uiColor.resolvedColor(with: theme.traits)).composited(over: back).luminance
    }

    private static func contrast(of foreground: UIColor, on background: UIColor, theme: Theme) -> Double {
        let back = RGBA(background.resolvedColor(with: theme.traits))
        let front = RGBA(foreground.resolvedColor(with: theme.traits)).composited(over: back)
        let lighter = max(front.luminance, back.luminance)
        let darker = min(front.luminance, back.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

private enum Theme: String, CaseIterable {
    case light
    case dark
    case lightIC = "light-ic"
    case darkIC = "dark-ic"

    var traits: UITraitCollection {
        let style: UIUserInterfaceStyle = (self == .light || self == .lightIC) ? .light : .dark
        let contrast: UIAccessibilityContrast = (self == .lightIC || self == .darkIC) ? .high : .normal
        return UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: style),
            UITraitCollection(accessibilityContrast: contrast),
        ])
    }
}

private struct RGBA: CustomStringConvertible {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// `0xRRGGBB`, 불투명.
    init(hex: Int) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    init(_ color: UIColor) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(red: Double(red), green: Double(green), blue: Double(blue), alpha: Double(alpha))
    }

    var description: String {
        String(format: "rgba(%.0f, %.0f, %.0f, %.2f)", red * 255, green * 255, blue * 255, alpha)
    }

    func composited(over background: RGBA) -> RGBA {
        RGBA(
            red: red * alpha + background.red * (1 - alpha),
            green: green * alpha + background.green * (1 - alpha),
            blue: blue * alpha + background.blue * (1 - alpha),
            alpha: 1
        )
    }

    /// WCAG 2 상대 휘도.
    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.039_28 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
