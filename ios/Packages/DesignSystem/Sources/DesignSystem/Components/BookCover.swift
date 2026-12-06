import SwiftUI

/// 책 제목으로 만든 색 표지. 표지 사진은 쓰지 않는다. 색은 `BookCoverPalette`에서 책마다 늘 같다.
public struct BookCover: View {
    /// 표지 크기. 큰 것(`.l`)은 서재 읽고 있는 책 칸, 중간(`.m`)은 독서 중 위 표지(SEO-232),
    /// 작은 것(`.s`)은 책 줄 앞(책 고르기, 책 거르기, 다 읽은 책, 같은 책 안내).
    public enum Size: Equatable, Sendable {
        /// 책 줄 앞. 36×52pt, 글자 없음.
        case s
        /// 독서 중 위 표지. 64×92pt, 제목을 표지 안에 쓴다.
        case m
        /// 서재 책장 칸. 제목을 표지 안에 쓴다.
        case l
        /// 홈 히어로의 읽고 있는 책. 112×164pt, 제목을 본명조로 쓴다.
        case xl

        public var width: CGFloat {
            switch self {
            case .s: 36
            case .m: 64
            case .l: 92
            case .xl: 112
            }
        }

        public var height: CGFloat {
            switch self {
            case .s: 52
            case .m: 92
            case .l: 132
            case .xl: 164
            }
        }

        /// 그리는 크기.
        public var frame: CGSize { CGSize(width: width, height: height) }

        /// 표지 안에 제목을 쓰는지. 작은 표지는 너무 작아 줄의 제목이 대신한다.
        public var showsTitle: Bool { self != .s }

        /// 책등 쪽(왼쪽) 모서리.
        var spineRadius: CGFloat {
            switch self {
            case .s, .m: 3
            case .l, .xl: 5
            }
        }

        /// 펼치는 쪽(오른쪽) 모서리.
        var edgeRadius: CGFloat {
            switch self {
            case .s: 6
            case .m: 7
            case .l: 9
            case .xl: 10
            }
        }

        var titleFont: Font {
            switch self {
            case .s, .m: .caption2.weight(.bold)
            case .l: .subheadline.weight(.bold)
            case .xl: DSFont.serif(.semibold, size: 20, relativeTo: .title3)
            }
        }

        var horizontalPadding: CGFloat {
            switch self {
            case .s, .m: 7
            case .l: 9
            case .xl: 14
            }
        }

        var verticalPadding: CGFloat {
            switch self {
            case .s, .m: 8
            case .l: 10
            case .xl: 16
            }
        }

        /// 책등 그늘 너비. 큰 표지만 왼쪽에 어두운 띠를 둬 책처럼 보인다.
        var spineShade: CGFloat {
            switch self {
            case .s, .m: 0
            case .l: 5
            case .xl: 6
            }
        }
    }

    let size: Size
    let title: String
    let paletteIndex: Int

    public init(_ size: Size = .l, title: String, paletteIndex: Int) {
        self.size = size
        self.title = title
        self.paletteIndex = paletteIndex
    }

    public var body: some View {
        Group {
            if size.showsTitle {
                Text(title)
                    .font(size.titleFont)
                    .foregroundStyle(.white)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, size.horizontalPadding)
                    .padding(.vertical, size.verticalPadding)
            } else {
                // 작은 표지는 색 면만. 제목은 옆 줄이 읽어 준다.
                Color.clear.accessibilityHidden(true)
            }
        }
        .padding(.leading, size.spineShade)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(alignment: .leading) {
            ZStack(alignment: .leading) {
                BookCoverPalette.color(at: paletteIndex)
                DSColor.coverSpine.frame(width: size.spineShade)
            }
            .clipShape(shape)
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: size.spineRadius, bottomLeadingRadius: size.spineRadius,
            bottomTrailingRadius: size.edgeRadius, topTrailingRadius: size.edgeRadius)
    }
}
