import DesignSystem
import Testing
import UIKit

@MainActor
@Suite
struct BookCoverPaletteTests {
    @Test("IOS-20 V5 index(for:)는 bk_1→4, bk_2→5, bk_3→0, bk_4→1이고 같은 ID는 같은 값")
    func paletteIndexForBookID() {
        #expect(BookCoverPalette.count == 6)
        #expect(BookCoverPalette.index(for: "bk_1") == 4)
        #expect(BookCoverPalette.index(for: "bk_2") == 5)
        #expect(BookCoverPalette.index(for: "bk_3") == 0)
        #expect(BookCoverPalette.index(for: "bk_4") == 1)
        #expect(BookCoverPalette.index(for: "bk_1") == BookCoverPalette.index(for: "bk_1"))
        #expect(BookCoverPalette.index(for: "bk_4") == BookCoverPalette.index(for: "bk_4"))
    }

    @Test("IOS-20 V6 팔레트 6색은 4테마 모두 흰색 대비 4.5 이상, #8e8e93은 미만")
    func paletteContrastOnWhite() {
        #expect(BookCoverPalette.count == 6)
        for index in 0..<BookCoverPalette.count {
            let color = BookCoverPalette.uiColor(at: index)
            for theme in CoverTheme.allCases {
                let resolved = color.resolvedColor(with: theme.traits)
                let ratio = ContrastRatio.ratio(resolved, .white)
                #expect(ratio >= 4.5, "팔레트 \(index) \(theme.rawValue) 대비 \(ratio)")
            }
        }

        // 대조군: systemGray 값은 흰색 위에서 4.5에 못 미친다
        let gray = UIColor(red: 0x8e / 255.0, green: 0x8e / 255.0, blue: 0x93 / 255.0, alpha: 1)
        let grayRatio = ContrastRatio.ratio(gray, .white)
        #expect(grayRatio < 4.5, "#8e8e93 대비 \(grayRatio)")
    }
}

private enum CoverTheme: String, CaseIterable {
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
