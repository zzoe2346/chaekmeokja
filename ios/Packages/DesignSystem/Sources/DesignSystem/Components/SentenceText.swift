import SwiftUI
import UIKit

/// 한글을 단어 단위로 줄바꿈하는 문장 글자.
///
/// SwiftUI `Text`에는 단어 단위 줄바꿈 설정이 없어 "시작하게"가 "시 / 작하게"로 끊긴다. 보이지 않는 단어 이음
/// 문자(U+2060)도 `Text`가 따르지 않았다. 그래서 `UILabel`의 `lineBreakStrategy = .hangulWordPriority`를 쓴다.
/// 글자 크기 설정은 환경의 `dynamicTypeSize`를 따르고, 색은 토큰의 동적 색이라 화면 모드와 대비 설정을 따른다.
struct SentenceText: UIViewRepresentable {
    let text: String
    let textStyle: UIFont.TextStyle
    let weight: UIFont.Weight
    let lineSpacing: CGFloat
    let color: DSColorToken
    let lineLimit: Int?
    /// 문장 본문이면 본명조(`DSFont.Serif`), 아니면 nil(시스템 글꼴).
    let serif: DSFont.Serif?

    init(
        _ text: String,
        textStyle: UIFont.TextStyle,
        weight: UIFont.Weight = .regular,
        lineSpacing: CGFloat = 0,
        color: DSColorToken,
        lineLimit: Int? = nil,
        serif: DSFont.Serif? = nil
    ) {
        self.text = text
        self.textStyle = textStyle
        self.weight = weight
        self.lineSpacing = lineSpacing
        self.color = color
        self.lineLimit = lineLimit
        self.serif = serif
    }

    /// 문장 스타일 그대로 그린다. 문장 본문이라 본명조.
    init(_ text: String, style: SentenceStyle, color: DSColorToken, lineLimit: Int? = nil) {
        switch style {
        case .quoteHero:
            self.init(
                text, textStyle: .title2, weight: .semibold, lineSpacing: style.lineSpacing, color: color,
                lineLimit: lineLimit, serif: style.serif)
        case .stage, .stageCompact, .stageSmall, .stageCard, .wrapQuote:
            self.init(
                text, textStyle: .title1, weight: .semibold, lineSpacing: style.lineSpacing, color: color,
                lineLimit: lineLimit, serif: style.serif)
        case .sentence:
            self.init(
                text, textStyle: .body, weight: .semibold, lineSpacing: style.lineSpacing, color: color,
                lineLimit: lineLimit, serif: style.serif)
        case .footnote:
            self.init(
                text, textStyle: .footnote, lineSpacing: style.lineSpacing, color: color, lineLimit: lineLimit,
                serif: style.serif)
        case .sentenceMuted, .body:
            self.init(
                text, textStyle: .body, lineSpacing: style.lineSpacing, color: color, lineLimit: lineLimit,
                serif: style.serif)
        }
    }

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        configure(label, environment: context.environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView label: UILabel, context: Context) -> CGSize? {
        configure(label, environment: context.environment)
        // 제안 너비가 없거나 무한이면 글자 자체 너비를 쓴다. 무한 너비를 돌려주지 않는다.
        let finiteWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let width = finiteWidth ?? CGFloat.greatestFiniteMagnitude
        let fitting = label.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        return CGSize(width: finiteWidth ?? fitting.width, height: fitting.height)
    }

    private func configure(_ label: UILabel, environment: EnvironmentValues) {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(environment.dynamicTypeSize))
        let base = UIFont.preferredFont(forTextStyle: textStyle, compatibleWith: traits)
        let font: UIFont
        if let serif {
            font = DSFont.serifUIFont(serif, pointSize: base.pointSize)
        } else {
            font = weight == .regular ? base : UIFont.systemFont(ofSize: base.pointSize, weight: weight)
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.lineBreakStrategy = .hangulWordPriority
        paragraph.lineBreakMode = .byWordWrapping

        label.numberOfLines = lineLimit ?? 0
        label.lineBreakStrategy = .hangulWordPriority
        label.attributedText = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color.uiColor, .paragraphStyle: paragraph]
        )
        // 줄 수를 자를 때만 끝에 말줄임표를 단다. 단락 스타일보다 늦게 정해야 적용된다.
        label.lineBreakMode = lineLimit == nil ? .byWordWrapping : .byTruncatingTail
    }
}
