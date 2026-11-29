import SwiftUI

/// 목록 안의 문장 한 줄. 위에 본명조 문장, 아래에 메타 한 줄(출처 왼쪽, 날짜 오른쪽).
/// 서재 최근 문장, 책 상세의 문장, 문장 상세의 연관 있는 문장이 같이 쓴다.
/// 한 문장만 크게 보이는 자리(문장 상세 머리, 오늘의 문장)는 `SentenceCard`를 쓴다.
public struct SentenceRow: View {
    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        public let text: String
        public let style: SentenceStyle
        public let lineLimit: Int?
        public let source: String?
        public let timeText: String?
        public let metaColor: DSColorToken
    }

    let text: String
    let source: String?
    let timeText: String?
    let lineLimit: Int?

    /// `lineLimit`이 `nil`이면 자르지 않는다.
    public init(text: String, source: String?, timeText: String? = nil, lineLimit: Int? = 3) {
        self.text = text
        self.source = source
        self.timeText = timeText
        self.lineLimit = lineLimit
    }

    public var parts: Parts {
        Parts(
            text: text, style: .sentenceMuted, lineLimit: lineLimit, source: source, timeText: timeText,
            metaColor: .inkTertiary)
    }

    public var body: some View {
        let parts = parts
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(parts.text)
                .sentenceStyle(parts.style)
                .foregroundStyle(DSColor.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(parts.lineLimit)
            if parts.source != nil || parts.timeText != nil {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                    if let source = parts.source {
                        Text(source)
                    }
                    Spacer(minLength: DSSpacing.s2)
                    if let timeText = parts.timeText {
                        // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                        Text(timeText).layoutPriority(1)
                    }
                }
                .dsTextStyle(.meta)
                .foregroundStyle(parts.metaColor.color)
            }
        }
        .padding(.vertical, DSSpacing.s1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
