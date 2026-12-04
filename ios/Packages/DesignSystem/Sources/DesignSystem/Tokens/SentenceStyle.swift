import SwiftUI

/// 문장 스타일. 문장 본문 글꼴(본명조)을 iOS 텍스트 스타일 크기에 맞추고 한글 줄 간격을 더한다.
public enum SentenceStyle: Sendable {
    case quoteHero
    case sentence
    case sentenceMuted
    case body
    /// 카드 안에 출처로 붙는 작은 문장(해보기의 출처 문장).
    case footnote
    /// 연출 화면 한 장 가득 보이는 문장(울림 장, SEO-284). 본명조 SemiBold 29, 줄 간격 8. 글자 크기 설정은 `title`을 따른다.
    case stage
    /// 울림 장 문장이 `stage`로는 문장 자리를 넘칠 때. 본명조 SemiBold 24, 줄 간격 6.
    case stageCompact
    /// 울림 장 문장이 `stageCompact`로도 넘칠 때와 쓰기 모드. 본명조 SemiBold 20, 줄 간격 5.
    case stageSmall
    /// 연출 화면의 카드 안 문장(인생문장 카드, SEO-284). 본명조 SemiBold 26.
    case stageCard
    /// 결산 장 인생문장 카드의 문장. 시제품(`FlowPrototypeView` WrapStage)대로 본명조 SemiBold 27.
    case wrapQuote

    /// 글자 크기 설정의 기준이 되는 iOS 텍스트 스타일.
    public var textStyle: Font.TextStyle {
        switch self {
        case .quoteHero: .title2
        case .stage, .stageCompact, .stageSmall, .stageCard: .title
        case .sentence, .sentenceMuted, .body: .body
        case .footnote: .footnote
        case .wrapQuote: .title
        }
    }

    /// 본명조 굵기. 굵게 쓰는 문장은 SemiBold(넣은 굵기 중 가장 굵음).
    public var serif: DSFont.Serif {
        switch self {
        case .quoteHero, .sentence, .stage, .stageCompact, .stageSmall, .stageCard, .wrapQuote: .semibold
        case .sentenceMuted, .body, .footnote: .regular
        }
    }

    /// 기본 글자 크기(Large)에서의 크기. `.title2` 22pt, `.body` 17pt.
    var baseSize: CGFloat {
        switch self {
        case .quoteHero: 22
        case .stage: 29
        case .stageCompact: 24
        case .stageSmall: 20
        case .stageCard: 26
        case .sentence, .sentenceMuted, .body: 17
        case .footnote: 13
        case .wrapQuote: 27
        }
    }

    public var font: Font {
        DSFont.serif(serif, size: baseSize, relativeTo: textStyle)
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .quoteHero: 4
        case .stage: 8
        case .stageCompact: 6
        case .stageSmall: 5
        case .stageCard: 6
        case .sentence, .sentenceMuted, .body: 3
        case .footnote: 2
        case .wrapQuote: 0
        }
    }
}

extension View {
    /// 문장 스타일의 글꼴과 줄 간격을 함께 입힌다.
    public func sentenceStyle(_ style: SentenceStyle) -> some View {
        font(style.font).lineSpacing(style.lineSpacing)
    }
}
