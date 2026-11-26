import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DesignTokenTests {
    @Test("IOS-02 V3 ink-secondary는 surface 위에서 4테마 모두 대비 4.5:1 이상이고 secondaryLabel 라이트는 미만이다")
    func inkSecondaryContrast() throws {
        let inkSecondary = try #require(DSColorToken(rawValue: "ink-secondary"))
        let surface = UIColor.secondarySystemGroupedBackground

        for theme in Theme.allCases {
            let ratio = contrast(of: inkSecondary.uiColor, on: surface, theme: theme)
            #expect(ratio >= 4.5, "ink-secondary \(theme.rawValue) 대비 \(ratio)")
        }

        let tertiaryLight = contrast(of: UIColor.secondaryLabel, on: surface, theme: .light)
        #expect(tertiaryLight < 4.5, "ink-tertiary(secondaryLabel) light 대비 \(tertiaryLight)")
    }

    @Test(
        "SEO-160 V5 카메라·형광펜 색 토큰을 라이트·다크로 풀면 → camera 검정 1, onCamera 흰색 1, onCameraSecondary 흰색 0.75, onCameraTertiary 흰색 0.5, cameraScrimLight 검정 0.35, cameraScrim 검정 0.6, cameraScrimHeavy 검정 0.85(두 모드 같음), highlighter 시스템 yellow 0.55, highlighterTip 시스템 yellow 1"
    )
    func cameraAndHighlighterColorValues() {
        let black = RGBA(red: 0, green: 0, blue: 0, alpha: 1)
        let white = RGBA(red: 1, green: 1, blue: 1, alpha: 1)
        let cases: [(name: String, color: Color, expected: RGBA)] = [
            ("camera", DSColor.camera, black),
            ("onCamera", DSColor.onCamera, white),
            ("onCameraSecondary", DSColor.onCameraSecondary, RGBA(red: 1, green: 1, blue: 1, alpha: 0.75)),
            ("onCameraTertiary", DSColor.onCameraTertiary, RGBA(red: 1, green: 1, blue: 1, alpha: 0.5)),
            ("cameraScrimLight", DSColor.cameraScrimLight, RGBA(red: 0, green: 0, blue: 0, alpha: 0.35)),
            ("cameraScrim", DSColor.cameraScrim, RGBA(red: 0, green: 0, blue: 0, alpha: 0.6)),
            ("cameraScrimHeavy", DSColor.cameraScrimHeavy, RGBA(red: 0, green: 0, blue: 0, alpha: 0.85)),
        ]
        for theme in [Theme.light, Theme.dark] {
            for item in cases {
                let actual = RGBA(UIColor(item.color).resolvedColor(with: theme.traits))
                #expect(
                    Self.isClose(actual, item.expected),
                    "\(item.name) \(theme.rawValue): \(actual), 기대 \(item.expected)")
            }

            let yellow = RGBA(UIColor.systemYellow.resolvedColor(with: theme.traits))
            let highlighter = RGBA(UIColor(DSColor.highlighter).resolvedColor(with: theme.traits))
            let tip = RGBA(UIColor(DSColor.highlighterTip).resolvedColor(with: theme.traits))
            let expectedHighlighter = RGBA(red: yellow.red, green: yellow.green, blue: yellow.blue, alpha: 0.55)
            let expectedTip = RGBA(red: yellow.red, green: yellow.green, blue: yellow.blue, alpha: 1)
            #expect(
                Self.isClose(highlighter, expectedHighlighter),
                "highlighter \(theme.rawValue): \(highlighter), 기대 \(expectedHighlighter)")
            #expect(Self.isClose(tip, expectedTip), "highlighterTip \(theme.rawValue): \(tip), 기대 \(expectedTip)")
        }
    }

    @Test("SEO-160 V6 선 두께 토큰 → DSStroke.hairline == 1, DSStroke.regular == 1.5")
    func strokeValues() {
        #expect(DSStroke.hairline == 1)
        #expect(DSStroke.regular == 1.5)
    }

    /// 채널마다 255 기준 1 안쪽, 알파 0.01 안쪽.
    private static func isClose(_ actual: RGBA, _ expected: RGBA) -> Bool {
        abs(actual.red - expected.red) * 255 <= 1 && abs(actual.green - expected.green) * 255 <= 1
            && abs(actual.blue - expected.blue) * 255 <= 1 && abs(actual.alpha - expected.alpha) <= 0.01
    }

    private func contrast(of foreground: UIColor, on background: UIColor, theme: Theme) -> Double {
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
