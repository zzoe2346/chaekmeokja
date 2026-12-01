import SwiftUI

/// 목록 줄 아래 감상 한 줄(SEO-256). 울림은 점 다섯 개(채운 수 = 단계)와 단계 이름, 감정은 칩.
/// 칩은 한 줄에 들어가는 만큼만 보이고 나머지는 "+N" 칩 하나로 줄인다. 한 줄 감상은 그리지 않는다.
/// 문구는 화면이 넘긴다.
public struct FeelingLine: View {
    /// 울림 단계 수. 점 개수.
    public static let levelCount = 5

    /// 울림 1~5(nil이면 점과 이름을 그리지 않는다), 단계 이름, 감정 이름.
    public struct Content: Equatable, Sendable {
        public let rating: Int?
        public let levelName: String?
        public let emotions: [String]

        public init(rating: Int?, levelName: String?, emotions: [String]) {
            self.rating = rating
            self.levelName = levelName
            self.emotions = emotions
        }

        /// 울림도 감정도 없으면 그릴 것이 없다.
        public var isEmpty: Bool { rating == nil && emotions.isEmpty }
    }

    let content: Content

    public init(_ content: Content) {
        self.content = content
    }

    /// 칩 `shown`개와 남은 수. 한 줄에 다 안 들어가면 앞에서부터 줄인다.
    public static func split(_ emotions: [String], shown: Int) -> (shown: [String], rest: Int) {
        let count = min(max(shown, 0), emotions.count)
        return (Array(emotions.prefix(count)), emotions.count - count)
    }

    public var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.s3) {
            if let rating = content.rating {
                level(rating)
                    .layoutPriority(1)
            }
            if !content.emotions.isEmpty {
                // 다 보이는 것부터 하나씩 줄여 가며 한 줄에 맞는 첫 모양을 고른다.
                ViewThatFits(in: .horizontal) {
                    ForEach(Array(stride(from: content.emotions.count, through: 0, by: -1)), id: \.self) { shown in
                        chips(Self.split(content.emotions, shown: shown))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func level(_ rating: Int) -> some View {
        HStack(alignment: .center, spacing: DSSpacing.s1) {
            HStack(spacing: 3) {
                ForEach(1...Self.levelCount, id: \.self) { index in
                    Circle()
                        .fill(index <= rating ? DSColor.brand : DSColor.controlOff)
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            if let name = content.levelName {
                Text(name)
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.brand)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }

    private func chips(_ split: (shown: [String], rest: Int)) -> some View {
        HStack(spacing: DSSpacing.s1) {
            ForEach(split.shown, id: \.self) { emotion in
                StatusChip(emotion, tone: .muted)
                    .fixedSize()
            }
            if split.rest > 0 {
                StatusChip("+\(split.rest)", tone: .muted)
                    .fixedSize()
            }
        }
    }
}
