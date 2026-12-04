import SwiftUI

/// 목록 줄 아래 울림 한 줄(SEO-256). 단계만큼 채운 별(1~5개)과 단계 이름(★★★ 스며듦). 감정과 한 줄 감상은 그리지 않는다.
/// 별 모양은 되짚어 보기 단계 버튼(`DSStarRating`)의 별과 같다. 문구는 화면이 넘긴다.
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
                // 단계만큼 채운 별만 그린다(★★★ 스며듦). 되짚어 보기 단계 버튼의 별과 같은 모양.
                HStack(spacing: 1) {
                    ForEach(0..<min(max(rating, 0), Self.levelCount), id: \.self) { _ in
                        Image(systemName: "star.fill")
                            .font(.footnote)
                            .foregroundStyle(DSColor.brand)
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
