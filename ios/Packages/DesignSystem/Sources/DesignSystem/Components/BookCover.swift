import SwiftUI

/// 책 제목으로 만든 색 표지. 표지 사진은 쓰지 않는다. 색은 `BookCoverPalette`에서 책마다 늘 같다.
public struct BookCover: View {
    /// 표지 크기. 서재·책 상세는 `.l`, 독서 중 위 표지는 `.m`(SEO-232).
    public enum Size: Equatable, Sendable {
        case l
        case m

        /// 그리는 크기.
        public var frame: CGSize {
            switch self {
            case .l: CGSize(width: 92, height: 132)
            case .m: CGSize(width: 64, height: 92)
            }
        }

        fileprivate var font: Font {
            switch self {
            case .l: .subheadline.weight(.bold)
            case .m: .caption2.weight(.bold)
            }
        }

        fileprivate var horizontalPadding: CGFloat {
            switch self {
            case .l: 9
            case .m: 7
            }
        }

        fileprivate var verticalPadding: CGFloat {
            switch self {
            case .l: 10
            case .m: 8
            }
        }

        fileprivate var spineRadius: CGFloat {
            switch self {
            case .l: 5
            case .m: 3
            }
        }

        fileprivate var edgeRadius: CGFloat {
            switch self {
            case .l: 9
            case .m: 7
            }
        }
    }

    let title: String
    let paletteIndex: Int
    let size: Size

    public init(title: String, paletteIndex: Int, size: Size = .l) {
        self.title = title
        self.paletteIndex = paletteIndex
        self.size = size
    }

    public var body: some View {
        Text(title)
            .font(size.font)
            .foregroundStyle(.white)
            .lineLimit(4)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, size.verticalPadding)
            .frame(width: size.frame.width, height: size.frame.height, alignment: .topLeading)
            .background(
                BookCoverPalette.color(at: paletteIndex),
                in: UnevenRoundedRectangle(
                    topLeadingRadius: size.spineRadius, bottomLeadingRadius: size.spineRadius,
                    bottomTrailingRadius: size.edgeRadius, topTrailingRadius: size.edgeRadius)
            )
    }
}
