import CoreText
import Foundation
import SwiftUI
import UIKit

/// 문장 본문 글꼴(본명조, Noto Serif KR). 사용자가 책에서 남긴 문장만 이 글꼴이고, 나머지 화면 글자는 시스템 글꼴이다
/// . 글꼴 파일은 SIL Open Font License 1.1이라 `Resources/Fonts/OFL.txt`를 같이 넣는다.
public enum DSFont {
    /// 이름은 글꼴 파일의 PostScript 이름. 문장 본문은 regular·semibold 둘이다.
    public enum Serif: String, CaseIterable, Sendable {
        case regular = "NotoSerifKR-Regular"
        case semibold = "NotoSerifKR-SemiBold"
        /// 앱 이름 "인생문장"과 탭 제목(홈 서재 문장 해보기 기록) 글자(900). 앱 아이콘·로고와 같은 굵기다.
        /// 가변 글꼴의 900 인스턴스에서 이 글자들만 남겨 작게 넣었으므로 다른 글자에는 쓰지 않는다.
        /// 탭 제목을 바꾸면 글꼴 파일에 그 글자를 더한다(`TabTitleGlyphTests`가 본다).
        case black = "NotoSerifKR-Black"

        /// 글꼴 파일 확장자.
        var fileExtension: String { self == .black ? "ttf" : "otf" }
    }

    /// 패키지 리소스 하나. 처리 방식에 따라 맨 위나 `Fonts` 아래에 있다.
    static func resourceURL(_ name: String, _ ext: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: ext)
            ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fonts")
    }

    /// 문장 글꼴의 라이선스 고지 전문(SIL OFL 1.1). 설정의 오픈소스 라이선스 화면이 보여 준다(QA4-11).
    public static var licenseText: String? {
        resourceURL("OFL", "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    private static let registration: Void = {
        for face in Serif.allCases {
            guard let url = resourceURL(face.rawValue, face.fileExtension) else { continue }
            // 이미 올렸으면 실패를 돌려주지만 그대로 쓸 수 있다.
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    /// 앱이 뜰 때 한 번 부른다. 여러 번 불러도 한 번만 올린다.
    public static func register() {
        _ = registration
    }

    /// 글자 크기 설정을 따르는 문장 글꼴(SwiftUI). 글꼴을 못 찾으면 시스템이 시스템 글꼴로 그린다.
    public static func serif(_ face: Serif, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        register()
        return .custom(face.rawValue, size: size, relativeTo: style)
    }

    /// 이미 글자 크기 설정을 반영한 크기(`pointSize`)의 문장 글꼴(UIKit). 못 찾으면 같은 굵기의 시스템 글꼴.
    static func serifUIFont(_ face: Serif, pointSize: CGFloat) -> UIFont {
        register()
        if let font = UIFont(name: face.rawValue, size: pointSize) { return font }
        let weight: UIFont.Weight =
            switch face {
            case .regular: .regular
            case .semibold: .semibold
            case .black: .black
            }
        return .systemFont(ofSize: pointSize, weight: weight)
    }
}
