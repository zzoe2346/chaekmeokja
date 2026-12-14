import SwiftUI

/// 문장 길이 등급. 길이는 공백을 포함한 글자 수다.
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
        /// 서재 카드. 긴 문장은 줄 수를 자르고 모두 보기 버튼을 단다.
        case library
        /// 문장 하나만 보는 화면(오늘의 문장, 문장 상세, 해보기 상세 출처). 자르지 않는다.
        case standalone
        /// 내 문장 목록. 따옴표 없이 `sentence` 스타일 최대 4줄, 아래 출처와 남긴 날 한 줄.
        case list
    }

    /// 내 문장 목록 카드의 줄 수.
    static let listLineLimit = 4

    /// 뷰가 그리는 값.
    public struct Parts {
        public let header: String?
        public let quotedText: String
        public let style: SentenceStyle
        public let lineLimit: Int?
        public let source: String?
        public let timeText: String
        public let showAll: DSPartAction?
    }

    let header: String?
    let text: String
    let source: String?
    let timeText: String
    let placement: Placement
    let showAllTitle: String?
    /// 큰따옴표로 감쌀지. 오늘의 문장은 켜고, 문장 상세와 해보기 상세 출처는 끈다. 목록 카드는 늘 끈다.
    let quoted: Bool
    let onShowAll: @MainActor () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        header: String? = nil,
        text: String,
        source: String?,
        timeText: String,
        placement: Placement,
        showAllTitle: String?,
        quoted: Bool = true,
        onShowAll: @escaping @MainActor () -> Void = {}
    ) {
        self.header = header
        self.text = text
        self.source = source
        self.timeText = timeText
        self.placement = placement
        self.showAllTitle = showAllTitle
        self.quoted = quoted
        self.onShowAll = onShowAll
    }

    public func parts(isAccessibilitySize: Bool) -> Parts {
        if placement == .list {
            return Parts(
                header: header, quotedText: text, style: .sentence, lineLimit: Self.listLineLimit, source: source,
                timeText: timeText, showAll: nil)
        }
        let tier = SentenceLength.tier(text)
        let limit = SentenceLength.lineLimit(placement: placement, tier: tier, isAccessibilitySize: isAccessibilitySize)
        return Parts(
            header: header,
            quotedText: quoted ? "\u{201C}\(text)\u{201D}" : text,
            style: tier.style,
            lineLimit: limit,
            source: source,
            timeText: timeText,
            showAll: limit == nil ? nil : showAllTitle.map { DSPartAction(title: $0, perform: onShowAll) }
        )
    }

    public var body: some View {
        let parts = parts(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
        if placement == .list {
            listCard(parts)
        } else {
            card(parts)
        }
    }

    private func card(_ parts: Parts) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let header = parts.header {
                Text(header)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.inkSecondary)
            }
            SentenceText(parts.quotedText, style: parts.style, color: .ink, lineLimit: parts.lineLimit)
            if let showAll = parts.showAll {
                Button(showAll.title, action: showAll.perform)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: DSSpacing.tapMin)
            }
            // 출처도 날짜도 없으면(문장 상세는 책 줄이 따로 있다) 줄을 두지 않는다.
            if parts.source != nil || !parts.timeText.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        if let source = parts.source { Text(source) }
                        Spacer(minLength: DSSpacing.s2)
                        Text(parts.timeText)
                    }
                    VStack(alignment: .leading) {
                        if let source = parts.source { Text(source) }
                        if !parts.timeText.isEmpty { Text(parts.timeText) }
                    }
                }
                .font(.caption)
                .foregroundStyle(DSColor.inkTertiary)
            }
        }
        .padding(.horizontal, DSSpacing.s5)
        .padding(.vertical, DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    /// 내 문장 목록 카드. 장식 따옴표와 색 막대는 두지 않는다.
    private func listCard(_ parts: Parts) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(parts.quotedText)
                .sentenceStyle(parts.style)
                .foregroundStyle(DSColor.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(parts.lineLimit)
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                if let source = parts.source {
                    Text(source)
                }
                Spacer(minLength: DSSpacing.s2)
                Text(parts.timeText)
                    // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                    .layoutPriority(1)
            }
            .font(.caption)
            .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(.horizontal, DSSpacing.s5)
        .padding(.vertical, DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
        .contentShape(.rect)
    }
}
