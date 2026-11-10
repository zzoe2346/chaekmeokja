import SwiftUI
import Testing
import UIKit

@testable import DesignSystem

/// 문장 본문 글꼴(본명조)이 패키지에 들어 있고 올라가는지.
@MainActor
@Suite
struct DSFontTests {
    @Test("문장 글꼴 두 굵기가 올라가 이름으로 찾아진다. 대조군: 넣지 않은 굵기(Bold)는 찾지 못함")
    func serifFacesRegister() {
        DSFont.register()
        for face in DSFont.Serif.allCases {
            #expect(UIFont(name: face.rawValue, size: 17) != nil, "\(face.rawValue)")
        }
        #expect(UIFont(name: "NotoSerifKR-Bold", size: 17) == nil)
    }

    @Test("문장 글꼴 UIFont는 받은 크기 그대로, 굵기별 파일을 쓴다")
    func serifUIFontUsesFace() {
        let font = DSFont.serifUIFont(.semibold, pointSize: 23)
        #expect(font.fontName == DSFont.Serif.semibold.rawValue)
        #expect(font.pointSize == 23)
    }

    @Test("라이선스 파일(OFL)이 글꼴과 함께 들어 있다")
    func licenseIsBundled() {
        #expect(DSFont.resourceURL("OFL", "txt") != nil)
    }

    @Test("설정에 보여 줄 라이선스 고지 전문을 읽는다")
    func licenseTextReads() {
        let text = DSFont.licenseText ?? ""
        #expect(text.contains("SIL Open Font License"))
    }
}
