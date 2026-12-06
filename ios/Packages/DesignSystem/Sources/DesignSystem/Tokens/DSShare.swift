import SwiftUI
import UIKit

/// 결산 공유 영상(세로 9:16 한 장, 360×640pt) 색. 시안(S1~S6) 원본 값 그대로다. 영상은 화면 모드와 상관없이 같은 그림이라
/// 라이트·다크 에셋을 쓰지 않는다. 앱 화면에는 쓰지 않는다.
public enum DSShareColor {
    /// 판 바탕 초록(#2F6B4F).
    public static let green = Color(red: 47 / 255, green: 107 / 255, blue: 79 / 255)
    /// 짙은 초록(#1F4A36). 장면을 넘기는 띠, 기록 카드.
    public static let greenDeep = Color(red: 31 / 255, green: 74 / 255, blue: 54 / 255)
    /// 옅은 초록(#A9C9B6). 날짜 꼬리표, 따옴표.
    public static let greenLight = Color(red: 169 / 255, green: 201 / 255, blue: 182 / 255)
    /// 종이(#F7F4EA). 형광펜 시안 바탕, 표지 카드.
    public static let paper = Color(red: 247 / 255, green: 244 / 255, blue: 234 / 255)
    /// 종이 위 글자(#17201B).
    public static let ink = Color(red: 23 / 255, green: 32 / 255, blue: 27 / 255)
    /// 종이 위 흐린 글자(#6B706B).
    public static let inkMuted = Color(red: 107 / 255, green: 112 / 255, blue: 107 / 255)
    /// 울림 별(#F2C94C).
    public static let star = Color(red: 242 / 255, green: 201 / 255, blue: 76 / 255)
    /// 형광펜(별 색 60%).
    public static let highlighter = star.opacity(0.6)
    /// 짙은 바탕 위 글자.
    public static let onDark = Color.white
    /// 짙은 바탕 위 흐린 글자(저자 70%).
    public static let onDarkSecondary = Color.white.opacity(0.7)
    /// 짙은 바탕 위 더 흐린 글자(숫자 이름 65%).
    public static let onDarkTertiary = Color.white.opacity(0.65)
    /// 기록 카드 숫자 이름(60%).
    public static let onDarkQuiet = Color.white.opacity(0.6)
    /// 짙은 바탕 위 가는 줄(25%).
    public static let onDarkRule = Color.white.opacity(0.25)
    /// 표지 그늘(35%).
    public static let coverShadow = Color.black.opacity(0.35)
    /// 카드 그늘(25%).
    public static let cardShadow = Color.black.opacity(0.25)
    /// 표지 색이나 흐린 표지 그림 위에 깔아 흰 글자를 읽히게 하는 어둠.
    public static let shade = Color.black.opacity(0.35)
    /// 별이 덜 찬 칸.
    public static let starOff = Color.white.opacity(0.25)
    /// 종이 위 별이 덜 찬 칸.
    public static let starOffOnPaper = Color.black.opacity(0.12)
}

/// 결산 공유 판의 글자 역할. 화면 글자(`DSTextStyle`)와 달리 정해진 판에 그려 영상 프레임이 되므로 글자 크기 설정을
/// 따르지 않는 고정 크기다. 크기, 굵기, 줄 높이는 시안 원본(CSS) 값 그대로다.
public struct DSShareTextStyle: Equatable, Sendable {
    /// 글꼴과 굵기.
    public enum Face: Equatable, Sendable {
        case sansRegular
        case sansMedium
        case sansBold
        case serifSemibold
        case serifBlack
    }

    public let face: Face
    public let size: CGFloat
    /// CSS `line-height` 배수.
    public let lineHeight: CGFloat
    /// CSS `letter-spacing`(pt).
    public let tracking: CGFloat

    public init(_ face: Face, size: CGFloat, lineHeight: CGFloat = 1, tracking: CGFloat = 0) {
        self.face = face
        self.size = size
        self.lineHeight = lineHeight
        self.tracking = tracking
    }

    // MARK: 시스템 글꼴

    /// 날짜 꼬리표 "12월 7일의 독서". 500 12, 글자 사이 .06em.
    public static let tag = DSShareTextStyle(.sansMedium, size: 12, tracking: 0.72)
    /// 작은 날짜 꼬리표. 500 11.
    public static let tagSmall = DSShareTextStyle(.sansMedium, size: 11, tracking: 0.66)
    /// 큰 표지 아래 저자. 400 13.
    public static let author = DSShareTextStyle(.sansRegular, size: 13)
    /// 저자, 제목 줄. 400 12, 줄 높이 1.3.
    public static let byline = DSShareTextStyle(.sansRegular, size: 12, lineHeight: 1.3)
    /// 작은 저자. 400 11, 줄 높이 1.4.
    public static let bylineSmall = DSShareTextStyle(.sansRegular, size: 11, lineHeight: 1.4)
    /// 숫자. 700 24.
    public static let statValue = DSShareTextStyle(.sansBold, size: 24)
    /// 숫자 이름. 400 11.
    public static let statLabel = DSShareTextStyle(.sansRegular, size: 11)
    /// 기록 카드 큰 숫자. 700 34.
    public static let statValueLarge = DSShareTextStyle(.sansBold, size: 34)
    /// 기록 카드 숫자 이름. 400 12.
    public static let statLabelLarge = DSShareTextStyle(.sansRegular, size: 12)
    /// 울림 별 12.
    public static let star = DSShareTextStyle(.sansRegular, size: 12)
    /// 큰 울림 별 14.
    public static let starLarge = DSShareTextStyle(.sansRegular, size: 14)

    // MARK: 본명조

    /// 큰 표지 아래 책 제목. 600 21, 줄 높이 1.3.
    public static let titleLarge = DSShareTextStyle(.serifSemibold, size: 21, lineHeight: 1.3)
    /// 표지 카드 책 제목. 600 17.
    public static let titleCard = DSShareTextStyle(.serifSemibold, size: 17)
    /// 작은 표지 옆 책 제목. 600 15, 줄 높이 1.3.
    public static let title = DSShareTextStyle(.serifSemibold, size: 15, lineHeight: 1.3)
    /// 600 14, 줄 높이 1.3.
    public static let titleSmall = DSShareTextStyle(.serifSemibold, size: 14, lineHeight: 1.3)
    /// 600 13, 줄 높이 1.3.
    public static let titleTiny = DSShareTextStyle(.serifSemibold, size: 13, lineHeight: 1.3)
    /// 기록 장면 머리 "오늘도 한 쪽 더 읽었어요". 600 26, 줄 높이 1.35.
    public static let headline = DSShareTextStyle(.serifSemibold, size: 26, lineHeight: 1.35)
    /// 따옴표. 600 44.
    public static let mark = DSShareTextStyle(.serifSemibold, size: 44)
    /// 카드 따옴표. 600 40.
    public static let markSmall = DSShareTextStyle(.serifSemibold, size: 40)
    /// 앱 이름 "인생문장". 본명조 900 15. 900 글꼴 파일에 있는 글자만 쓴다(앱 이름).
    public static let logo = DSShareTextStyle(.serifBlack, size: 15)
    /// 끝 장면 앱 이름. 본명조 900 26.
    public static let outroName = DSShareTextStyle(.serifBlack, size: 26)
    /// 끝 장면 "App Store에서 '인생문장' 검색". 500 14.
    public static let outroSearch = DSShareTextStyle(.sansMedium, size: 14)

    /// 문장 본문. 시안마다 크기와 줄 높이가 다르고(23~29, 1.45~1.5), 긴 문장은 판에 맞게 줄인다.
    public static func quote(size: CGFloat, lineHeight: CGFloat) -> DSShareTextStyle {
        DSShareTextStyle(.serifSemibold, size: size, lineHeight: lineHeight)
    }

    /// 같은 역할을 `scale`배 크기로.
    public func scaled(_ scale: CGFloat) -> DSShareTextStyle {
        DSShareTextStyle(face, size: size * scale, lineHeight: lineHeight, tracking: tracking * scale)
    }

    public var font: Font {
        switch face {
        case .sansRegular: .system(size: size, weight: .regular)
        case .sansMedium: .system(size: size, weight: .medium)
        case .sansBold: .system(size: size, weight: .bold)
        case .serifSemibold: Self.serif(.semibold, size: size)
        case .serifBlack: Self.serif(.black, size: size)
        }
    }

    /// 한 줄의 높이(CSS 줄 상자).
    public var linePoints: CGFloat { size * lineHeight }

    /// CSS 줄 높이와 글꼴 본래 줄 높이의 차이. 반씩 위아래로 나눠 CSS처럼 글자를 줄 상자 가운데 둔다.
    public var leading: CGFloat { linePoints - uiFont.lineHeight }

    public var uiFont: UIFont {
        switch face {
        case .sansRegular: .systemFont(ofSize: size, weight: .regular)
        case .sansMedium: .systemFont(ofSize: size, weight: .medium)
        case .sansBold: .systemFont(ofSize: size, weight: .bold)
        case .serifSemibold: DSFont.serifUIFont(.semibold, pointSize: size)
        case .serifBlack: DSFont.serifUIFont(.black, pointSize: size)
        }
    }

    private static func serif(_ face: DSFont.Serif, size: CGFloat) -> Font {
        DSFont.register()
        return .custom(face.rawValue, fixedSize: size)
    }
}

extension View {
    /// 결산 공유 판의 글자 역할을 입힌다. 줄 높이는 CSS처럼 줄 상자 높이로 맞춘다. 색은 쓰는 곳이 정한다.
    public func dsShareText(_ style: DSShareTextStyle) -> some View {
        self.font(style.font)
            .tracking(style.tracking)
            .lineSpacing(max(0, style.leading))
            .padding(.vertical, style.leading / 2)
    }
}

/// 결산 공유 판의 배치 값. 시안 원본(CSS)의 간격 그대로다. 자리(left, top)는 시안마다 판 코드에 둔다.
public enum DSShareLayout {
    /// 판 크기.
    public static let width: CGFloat = 360
    public static let height: CGFloat = 640
    /// 판 가장자리 여백.
    public static let margin: CGFloat = 28
    /// 끝 장면 앱 아이콘 한 변과 모서리.
    public static let outroIcon: CGFloat = 84
    public static let outroIconRadius: CGFloat = 19
    /// 끝 장면 줄 사이(아이콘, 앱 이름, 검색 안내, 배지).
    public static let outroGap: CGFloat = 14
    /// 끝 장면 공식 App Store 배지 높이(배지 지침의 최소 높이 이상).
    public static let outroBadgeHeight: CGFloat = 40
    /// 별 사이.
    public static let starGap: CGFloat = 2
    /// 숫자 칸 사이.
    public static let statGap: CGFloat = 26
    /// 숫자와 그 이름 사이.
    public static let statLabelGap: CGFloat = 6
    /// 작은 표지와 제목 사이(S1).
    public static let coverRowGapTight: CGFloat = 10
    /// 작은 표지와 제목 사이(S2, S3).
    public static let coverRowGap: CGFloat = 12
    /// 작은 표지와 제목 사이(S6).
    public static let coverRowGapWide: CGFloat = 14
    /// 꼬리표와 제목 사이(S2).
    public static let bylineGap: CGFloat = 6
    /// 꼬리표와 제목 사이(S6).
    public static let bylineGapWide: CGFloat = 8
    /// 문장 낱말 사이(글자 크기 배).
    public static let wordGap: CGFloat = 0.28
    /// 형광펜이 줄 상자 위에서 내려오는 자리와 두께(줄 상자 높이 배). 28pt, 줄 높이 1.5에서 위 14, 두께 20.
    public static let highlightTop: CGFloat = 14 / 42
    public static let highlightHeight: CGFloat = 20 / 42
    /// 형광펜이 글자 앞으로 나오는 길이.
    public static let highlightLead: CGFloat = 4
    /// 가는 줄 두께.
    public static let rule: CGFloat = 1
    /// 넘기는 카드.
    public static let cardWidth: CGFloat = 280
    public static let cardHeight: CGFloat = 360
    public static let cardRadius: CGFloat = 18
    public static let cardShadowRadius: CGFloat = 15
    public static let cardShadowY: CGFloat = 12
    public static let cardPaddingVertical: CGFloat = 34
    public static let cardPaddingHorizontal: CGFloat = 26
    /// 표지 카드 안 사이.
    public static let cardGap: CGFloat = 16
    /// 기록 카드 숫자 사이.
    public static let cardStatGap: CGFloat = 22
    /// 카드 따옴표와 문장 사이.
    public static let cardMarkGap: CGFloat = 6
    /// 카드 문장과 별 사이.
    public static let cardStarsGap: CGFloat = 14
    /// 카드 별과 책 제목 사이.
    public static let cardTitleGap: CGFloat = 22
    /// 흐린 표지 그림 바탕의 번짐.
    public static let coverBlur: CGFloat = 30
}
