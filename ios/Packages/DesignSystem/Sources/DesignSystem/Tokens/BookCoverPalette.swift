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
