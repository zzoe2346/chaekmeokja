import SwiftUI
import UIKit

/// 읽는 책 색 표지의 색 6개. 에셋 `book-cover-1`~`6`에 라이트, 다크, 대비 증가 변형이 있고,
/// 모든 변형에서 흰 글자와의 대비가 4.5:1 이상이다.
public enum BookCoverPalette {
    public static let count = 6

    /// 책 ID로 고른 색 번호(0부터). UTF-8 바이트의 FNV-1a 32비트 값을 `count`로 나눈 나머지라
    /// 실행과 기기가 바뀌어도 같다. Swift `hashValue`는 실행마다 바뀌어 쓰지 않는다.
    public static func index(for bookID: String) -> Int {
        var hash: UInt32 = 0x811C_9DC5
        for byte in bookID.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x0100_0193
        }
        return Int(hash % UInt32(count))
    }

    /// 화면 모드와 대비 설정에 따라 바뀌는 색.
    public static func uiColor(at index: Int) -> UIColor {
        let number = ((index % count) + count) % count + 1
        return UIColor(named: "book-cover-\(number)", in: .module, compatibleWith: nil) ?? .darkGray
    }

    public static func color(at index: Int) -> Color { Color(uiColor: uiColor(at: index)) }

    // MARK: 홈 히어로

    /// 홈 히어로 바탕. 표지 색을 옅게 편 면이다. 라이트는 흰색 쪽으로 84%, 다크는 검정 쪽으로 60% 섞는다.
    public static func heroTint(at index: Int) -> Color {
        Color(
            uiColor: dynamic(index) { cover, isDark in
                isDark ? mix(cover, toward: .black, amount: 0.6) : mix(cover, toward: .white, amount: 0.84)
            })
    }

    /// 히어로 바탕 위 글자(책 제목, 앱 이름). 라이트는 표지 색을 45%로 어둡게, 다크는 흰색 쪽으로 88%.
    public static func heroInk(at index: Int) -> Color {
        Color(
            uiColor: dynamic(index) { cover, isDark in
                isDark ? mix(cover, toward: .white, amount: 0.88) : mix(cover, toward: .black, amount: 0.55)
            })
    }

    /// 히어로 바탕 위 흐린 글자(문장 수). 라이트는 표지 색을 70%로, 다크는 흰색 쪽으로 65%.
    public static func heroInkSecondary(at index: Int) -> Color {
        Color(
            uiColor: dynamic(index) { cover, isDark in
                isDark ? mix(cover, toward: .white, amount: 0.65) : mix(cover, toward: .black, amount: 0.3)
            })
    }

    /// 화면 모드에 맞춰 푼 표지 색으로 새 색을 만든다.
    private static func dynamic(_ index: Int, _ make: @escaping @Sendable (UIColor, Bool) -> UIColor) -> UIColor {
        UIColor { traits in
            make(uiColor(at: index).resolvedColor(with: traits), traits.userInterfaceStyle == .dark)
        }
    }

    /// `color`를 `target` 쪽으로 `amount`(0~1)만큼 섞는다.
    static func mix(_ color: UIColor, toward target: UIColor, amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0
        var g1: CGFloat = 0
        var b1: CGFloat = 0
        var a1: CGFloat = 0
        var r2: CGFloat = 0
        var g2: CGFloat = 0
        var b2: CGFloat = 0
        var a2: CGFloat = 0
        color.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        target.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount, blue: b1 + (b2 - b1) * amount, alpha: 1)
    }
}

/// WCAG 2 대비 비율.
public enum ContrastRatio {
    /// 이미 해석된 두 불투명 색의 대비. 1에서 21 사이.
    public static func ratio(_ first: UIColor, _ second: UIColor) -> Double {
        let a = luminance(first)
        let b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private static func luminance(_ color: UIColor) -> Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func linear(_ value: CGFloat) -> Double {
            let channel = Double(value)
            return channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
