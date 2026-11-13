import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DesignTokenTests {
    @Test("IOS-02 V1 tokens.json 색 토큰 중 danger를 뺀 15개가 DSColor에 이름대로 있다")
    func colorTokenNames() throws {
        let tokens = try TokenFile.load()
        let expected = Set(tokens.color.tokens.map(\.name)).subtracting(["danger"])
        #expect(expected.count == 15)

        let names = Set(DSColorToken.allCases.map(\.rawValue))
        let missing = expected.subtracting(names)
        #expect(missing.isEmpty, "빠진 이름: \(missing.sorted())")
        #expect(!names.contains("danger"))

        let colors: [Color] = [
            DSColor.bg, DSColor.surface, DSColor.surfaceSunken, DSColor.separator, DSColor.ink,
            DSColor.inkSecondary, DSColor.inkTertiary, DSColor.controlOff, DSColor.action, DSColor.onAction,
            DSColor.brand, DSColor.brandTint, DSColor.onBrand, DSColor.warning, DSColor.warningTint,
        ]
        #expect(colors.count == 15)
    }

    @Test("IOS-02 V2 커스텀 색 6개의 4테마 값이 tokens.json과 같고 라이트와 다크가 다르다")
    func customColorValues() throws {
        let tokens = try TokenFile.load()
        let customNames = ["ink-secondary", "brand", "brand-tint", "on-brand", "warning", "warning-tint"]

        for name in customNames {
            let token = try #require(DSColorToken(rawValue: name), "\(name) 토큰이 없다")
            let values = try #require(tokens.color.tokens.first { $0.name == name }?.value)

            for theme in Theme.allCases {
                let hex = try #require(values[theme.rawValue])
                let expected = try RGBA(hex: hex)
                let actual = RGBA(token.uiColor.resolvedColor(with: theme.traits))
                #expect(
                    actual.isClose(to: expected),
                    "\(name) \(theme.rawValue): \(actual) != \(hex)"
                )
            }

            let light = RGBA(token.uiColor.resolvedColor(with: Theme.light.traits))
            let dark = RGBA(token.uiColor.resolvedColor(with: Theme.dark.traits))
            #expect(!light.isClose(to: dark), "\(name) 라이트와 다크가 같다")
        }
    }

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

    @Test("IOS-02 V4 DSSpacing과 DSRadius 값이 tokens.json과 같다")
    func spacingAndRadius() throws {
        let tokens = try TokenFile.load()
        let spacing = try tokens.spacing.points()
        let radius = try tokens.radius.points()

        let expectedSpacing: [(String, CGFloat)] = [
            ("space-1", DSSpacing.s1), ("space-2", DSSpacing.s2), ("space-3", DSSpacing.s3),
            ("space-4", DSSpacing.s4), ("space-5", DSSpacing.s5), ("space-6", DSSpacing.s6), ("space-8", DSSpacing.s8),
            ("tap-min", DSSpacing.tapMin),
        ]
        for (name, actual) in expectedSpacing {
            let value = try #require(spacing[name], "tokens.json에 \(name)이 없다")
            #expect(actual == value, "\(name): \(actual) != \(value)")
        }
        #expect(DSSpacing.tapMin == 44)

        let expectedRadius: [(String, CGFloat)] = [
            ("radius-sm", DSRadius.sm), ("radius-md", DSRadius.md), ("radius-lg", DSRadius.lg),
        ]
        for (name, actual) in expectedRadius {
            let value = try #require(radius[name], "tokens.json에 \(name)이 없다")
            #expect(actual == value, "\(name): \(actual) != \(value)")
        }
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

    init(hex: String) throws {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else {
            throw TokenError.badValue(hex)
        }
        let rgb = digits.count == 8 ? value >> 8 : value
        let alpha = digits.count == 8 ? Double(value & 0xFF) / 255 : 1
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }

    var description: String {
        String(format: "rgba(%.0f, %.0f, %.0f, %.2f)", red * 255, green * 255, blue * 255, alpha)
    }

    func isClose(to other: RGBA) -> Bool {
        let tolerance = 1.0 / 255 + 0.000_1
        return abs(red - other.red) <= tolerance
            && abs(green - other.green) <= tolerance
            && abs(blue - other.blue) <= tolerance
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

private enum TokenError: Error {
    case badValue(String)
}

private struct TokenFile: Decodable {
    struct ColorGroup: Decodable {
        let tokens: [ColorToken]
    }

    struct ColorToken: Decodable {
        let name: String
        let value: [String: String]
    }

    struct SizeGroup: Decodable {
        let tokens: [SizeToken]

        func points() throws -> [String: CGFloat] {
            var result: [String: CGFloat] = [:]
            for token in tokens {
                guard token.value.hasSuffix("px"), let number = Double(token.value.dropLast(2)) else {
                    throw TokenError.badValue(token.value)
                }
                result[token.name] = CGFloat(number)
            }
            return result
        }
    }

    struct SizeToken: Decodable {
        let name: String
        let value: String
    }

    let color: ColorGroup
    let spacing: SizeGroup
    let radius: SizeGroup

    /// 저장소의 `docs/design/tokens.json`을 읽는다. 이 파일에서 다섯 단계 위가 저장소 루트다.
    static func load() throws -> TokenFile {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // DesignSystem
            .deletingLastPathComponent()  // Packages
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
            .appendingPathComponent("docs/design/tokens.json")
        return try JSONDecoder().decode(TokenFile.self, from: Data(contentsOf: url))
    }
}
