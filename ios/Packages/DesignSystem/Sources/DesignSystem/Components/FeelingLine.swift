import SwiftUI

/// 목록 줄 아래 울림 한 줄(SEO-256). 별 다섯 개(채운 수 = 단계)와 단계 이름. 감정과 한 줄 감상은 그리지 않는다.
/// 별 모양은 고르는 별(`DSStarRating`)과 같다. 문구는 화면이 넘긴다.
public struct FeelingLine: View {
    /// 울림 단계 수. 별 개수.
    public static let levelCount = 5

    /// 울림 1~5(nil이면 그리지 않는다)와 단계 이름.
    public struct Content: Equatable, Sendable {
        public let rating: Int?
        public let levelName: String?

        public init(rating: Int?, levelName: String?) {
            self.rating = rating
            self.levelName = levelName
        }

        /// 울림이 없으면 그릴 것이 없다.
        public var isEmpty: Bool { rating == nil }
    }

    let content: Content

    public init(_ content: Content) {
        self.content = content
    }

    public var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.s1) {
            if let rating = content.rating {
                HStack(spacing: 1) {
                    ForEach(1...Self.levelCount, id: \.self) { index in
                        Image(systemName: index <= rating ? "star.fill" : "star")
                            .font(.caption2)
                            .foregroundStyle(index <= rating ? DSColor.brand : DSColor.controlOff)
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
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
