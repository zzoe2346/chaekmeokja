import SwiftUI

/// 문장 스타일. 문장 본문 글꼴(본명조)을 iOS 텍스트 스타일 크기에 맞추고 한글 줄 간격을 더한다.
public enum SentenceStyle: Sendable {
    case quoteHero
    case sentence
    case sentenceMuted
    case body
    /// 카드 안에 출처로 붙는 작은 문장(해보기의 출처 문장).
    case footnote

    /// 글자 크기 설정의 기준이 되는 iOS 텍스트 스타일.
    public var textStyle: Font.TextStyle {
        switch self {
        case .quoteHero: .title2
        case .sentence, .sentenceMuted, .body: .body
        case .footnote: .footnote
        }
    }

    /// 본명조 굵기. 굵게 쓰는 문장은 SemiBold(넣은 굵기 중 가장 굵음).
    public var serif: DSFont.Serif {
        switch self {
        case .quoteHero, .sentence: .semibold
        case .sentenceMuted, .body, .footnote: .regular
        }
    }

    /// 기본 글자 크기(Large)에서의 크기. `.title2` 22pt, `.body` 17pt.
    var baseSize: CGFloat {
        switch self {
        case .quoteHero: 22
        case .sentence, .sentenceMuted, .body: 17
        case .footnote: 13
        }
    }

    public var font: Font {
        DSFont.serif(serif, size: baseSize, relativeTo: textStyle)
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .quoteHero: 4
        case .sentence, .sentenceMuted, .body: 3
        case .footnote: 2
        }
    }
}

extension View {
    /// 문장 스타일의 글꼴과 줄 간격을 함께 입힌다.
    public func sentenceStyle(_ style: SentenceStyle) -> some View {
        font(style.font).lineSpacing(style.lineSpacing)
    }
}

/// 문장 탭 한 장씩 보기의 문장 크기. 글자 수가 많을수록 작게 써서 한 화면에 들어가게 한다.
public enum PageSentenceSize {
    /// 30자까지 28pt, 60자 25, 100자 22, 160자 20, 240자 18, 그보다 길면 16.
    public static func size(forLength length: Int) -> CGFloat {
        switch length {
        case ..<31: 28
        case ..<61: 25
        case ..<101: 22
        case ..<161: 20
        case ..<241: 18
        default: 16
        }
    }
}

extension View {
    /// 한 장씩 보기 문장. 본명조 SemiBold(얇아 보여 굵게), 크기는 글자 수로 고르고 글자 크기 설정을 따른다. 줄 간격은 크기의 절반.
    public func pageSentenceStyle(length: Int) -> some View {
        let size = PageSentenceSize.size(forLength: length)
        return font(DSFont.serif(.semibold, size: size, relativeTo: .body)).lineSpacing(size * 0.5)
    }
}
