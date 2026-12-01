import SwiftUI

/// 서재 맨 위 오늘의 문장 카드(SEO-233). `brand-tint` 면, 모서리 xl, 안쪽 s5. 카드 전체가 버튼 하나다.
/// 책 색은 쓰지 않는다(서재 응답의 오늘의 문장에 책 id가 없다).
public struct TodaySentenceCard: View {
    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        public let background: DSColorToken
        public let cornerRadius: CGFloat
        public let padding: CGFloat
        /// 큰따옴표로 감싼 문장.
        public let quotedText: String
        public let style: SentenceStyle
        /// 긴 문장만 줄 수를 자른다(서재 카드 규칙, `SentenceLength.lineLimit`).
        public let lineLimit: Int?
    }

    let title: String
    let text: String
    let source: String
    let accessibilityLabel: String
    let accessibilityHint: String
    let action: @MainActor () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        title: String,
        text: String,
        source: String,
        accessibilityLabel: String,
        accessibilityHint: String,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.text = text
        self.source = source
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
        self.action = action
    }

    public func parts(isAccessibilitySize: Bool) -> Parts {
        let quoted = "\u{201C}\(text)\u{201D}"
        let tier = SentenceLength.tier(quoted)
        return Parts(
            background: .brandTint,
            cornerRadius: DSRadius.xl,
            padding: DSSpacing.s5,
            quotedText: quoted,
            style: tier.style,
            lineLimit: SentenceLength.lineLimit(
                placement: .library, tier: tier, isAccessibilitySize: isAccessibilitySize)
        )
    }

    public var body: some View {
        let parts = parts(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
        Button(action: action) {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                Text(title)
                    .dsTextStyle(.sectionTitle)
                    .foregroundStyle(DSColor.brand)
                Text(parts.quotedText)
                    .sentenceStyle(parts.style)
                    .foregroundStyle(DSColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(parts.lineLimit)
                HStack {
                    Text(source)
                    Spacer(minLength: DSSpacing.s2)
                    Image(systemName: "chevron.right")
                }
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.brand)
            }
            .padding(parts.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(parts.background.color, in: .rect(cornerRadius: parts.cornerRadius))
            .dsCardShadow()
            .contentShape(.rect(cornerRadius: parts.cornerRadius))
        }
        .dsPressable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(.isButton)
    }
}
