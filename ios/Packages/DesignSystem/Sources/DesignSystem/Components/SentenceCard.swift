import SwiftUI

/// 문장 길이 등급(`design-system.md` "문장 길이 규칙"). 길이는 공백을 포함한 글자 수다.
public enum SentenceLength: Equatable, Sendable {
    /// 40자 이하
    case short
    /// 41~90자
    case medium
    /// 90자 초과
    case long

    /// 등급 경계. 디자인 규칙의 시작값이다(정책 값이 아니다).
    static let shortMax = 40
    static let mediumMax = 90

    public static func tier(_ text: String) -> SentenceLength {
        switch text.count {
        case ...shortMax: .short
        case ...mediumMax: .medium
        default: .long
        }
    }

    public var style: SentenceStyle {
        switch self {
        case .short: .quoteHero
        case .medium: .sentence
        case .long: .body
        }
    }

    /// 줄 수 제한. 자르는 곳은 서재 카드의 긴 문장뿐이다. `nil`이면 자르지 않는다.
    public static func lineLimit(
        placement: SentenceCard.Placement, tier: SentenceLength, isAccessibilitySize: Bool
    ) -> Int? {
        guard placement == .library, tier == .long else { return nil }
        return isAccessibilitySize ? 6 : 4
    }
}

/// 책 문장 하나를 보여 주는 카드.
public struct SentenceCard: View {
    public enum Placement: Equatable, Sendable {
        /// 서재 카드. 긴 문장은 줄 수를 자르고 "전체 보기"를 단다.
        case library
        /// 문장 하나만 보는 화면(복습 카드, 문장 상세). 자르지 않는다.
        case standalone
    }

    /// 뷰가 그리는 값.
    public struct Parts {
        public let header: String?
        public let quotedText: String
        public let style: SentenceStyle
        public let lineLimit: Int?
        public let source: String
        public let timeText: String
        public let showAll: DSPartAction?
    }

    let header: String?
    let text: String
    let source: String
    let timeText: String
    let placement: Placement
    let onShowAll: @MainActor () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        header: String? = nil,
        text: String,
        source: String,
        timeText: String,
        placement: Placement,
        onShowAll: @escaping @MainActor () -> Void = {}
    ) {
        self.header = header
        self.text = text
        self.source = source
        self.timeText = timeText
        self.placement = placement
        self.onShowAll = onShowAll
    }

    public func parts(isAccessibilitySize: Bool) -> Parts {
        let tier = SentenceLength.tier(text)
        let limit = SentenceLength.lineLimit(placement: placement, tier: tier, isAccessibilitySize: isAccessibilitySize)
        return Parts(
            header: header,
            quotedText: "\u{201C}\(text)\u{201D}",
            style: tier.style,
            lineLimit: limit,
            source: source,
            timeText: timeText,
            showAll: limit == nil ? nil : DSPartAction(title: "전체 보기", perform: onShowAll)
        )
    }

    public var body: some View {
        let parts = parts(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let header = parts.header {
                Text(header)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.inkSecondary)
            }
            Text(parts.quotedText)
                .sentenceStyle(parts.style)
                .foregroundStyle(DSColor.ink)
                .lineLimit(parts.lineLimit)
                .fixedSize(horizontal: false, vertical: true)
            if let showAll = parts.showAll {
                Button(showAll.title, action: showAll.perform)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: DSSpacing.tapMin)
            }
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(parts.source)
                    Spacer(minLength: DSSpacing.s2)
                    Text(parts.timeText)
                }
                VStack(alignment: .leading) {
                    Text(parts.source)
                    Text(parts.timeText)
                }
            }
            .font(.caption)
            .foregroundStyle(DSColor.inkTertiary)
        }
        .padding(DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
    }
}
