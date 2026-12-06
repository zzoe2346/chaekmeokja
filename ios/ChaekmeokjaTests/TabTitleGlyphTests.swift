import CoreText
import DesignSystem
import Testing
import UIKit

@testable import Chaekmeokja

/// 탭 제목은 본명조 900(`DSTextStyle.tabTitle`)인데 글꼴 파일에는 앱 이름과 탭 제목 글자만 있다.
/// 없는 글자는 시스템 글꼴로 그려져 한 제목 안에서 굵기가 섞인다.
@MainActor
@Suite
struct TabTitleGlyphTests {
    private static func covers(_ text: String) throws -> Bool {
        DSFont.register()
        let font = try #require(UIFont(name: DSFont.Serif.black.rawValue, size: 24))
        let utf16 = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        return CTFontGetGlyphsForCharacters(font as CTFont, utf16, &glyphs, utf16.count)
    }

    @Test("TAB-900 탭 이름, 탭 큰 제목(서재 문장 해보기 기록), 앱 이름 → 900 글꼴에 모든 글자가 있음. 대조군: 책 제목 \"데미안\"은 없음")
    func tabTitlesAreInBlackFont() throws {
        let titles =
            MainTab.allCases.map(\.title) + [
                String(localized: .libraryTitle), String(localized: .mySentencesTitle),
                String(localized: .actionListTitle), String(localized: .statsTitle), "인생문장",
            ]
        for title in titles {
            #expect(try Self.covers(title), "\(title)의 글자가 900 글꼴에 없다")
        }
        #expect(try !Self.covers("데미안"))
    }
}
