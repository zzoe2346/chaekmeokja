import SwiftUI

/// 문장 스타일. iOS 텍스트 스타일 위에 한글 줄 간격만 더한다(`design-system.md` "글자").
public enum SentenceStyle: Sendable {
    case quoteHero
    case sentence
    case sentenceMuted
    case body

    public var font: Font {
        switch self {
        case .quoteHero: .title2.bold()
        case .sentence: .body.weight(.semibold)
        case .sentenceMuted, .body: .body
        }
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .quoteHero: 4
        case .sentence, .sentenceMuted, .body: 3
        }
    }
}

extension View {
    /// 문장 스타일의 글꼴과 줄 간격을 함께 입힌다.
    public func sentenceStyle(_ style: SentenceStyle) -> some View {
        font(style.font).lineSpacing(style.lineSpacing)
    }
}
