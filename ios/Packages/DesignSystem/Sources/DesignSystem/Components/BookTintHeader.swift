import SwiftUI

/// 책 상세 머리. 그 책 색(`BookCoverPalette`) 면에 표지, 상태 칩, 제목, 저자를 둔다(SEO-228).
/// 칩은 넘긴 칩의 글자를 그대로 쓰고 색만 책 색 위 갈래(`StatusChip.Tone.onBook`)로 바꾼다.
public struct BookTintHeader: View {
    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        /// 면 색 번호(`BookCoverPalette`). 표지와 같은 색이다.
        public let paletteIndex: Int
        public let cornerRadius: CGFloat
        public let padding: CGFloat
        public let titleColor: DSColorToken
        public let authorColor: DSColorToken
    }

    let title: String
    let author: String?
    let paletteIndex: Int
    let status: StatusChip
    /// 책 찾기로 넣은 책의 표지 그림 주소. 없으면 색 표지.
    let coverURL: URL?
    /// 출판사. 저자 아래 한 줄. 없으면 줄이 없다.
    let publisher: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        title: String, author: String?, paletteIndex: Int, status: StatusChip, coverURL: URL? = nil,
        publisher: String? = nil
    ) {
        self.coverURL = coverURL
        self.publisher = publisher
        self.title = title
        self.author = author
        self.paletteIndex = paletteIndex
        self.status = status
    }

    public var parts: Parts {
        Parts(
            paletteIndex: paletteIndex,
            cornerRadius: DSRadius.xl,
            padding: DSSpacing.s5,
            titleColor: .onBook,
            authorColor: .onBookSecondary
        )
    }

    /// 머리 안에 그리는 칩. 책 색 위라 `on-book-fill` 면.
    public var statusChip: StatusChip { status.tone(.onBook) }

    public var body: some View {
        let parts = parts
        // 큰 글자에서는 제목이 눌리지 않게 표지 아래로 글을 내린다.
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DSSpacing.s4))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: DSSpacing.s4))
        layout {
            BookCover(title: title, paletteIndex: paletteIndex, imageURL: coverURL)
                // 표지와 면이 같은 색이라 테로 표지 자리를 보인다.
                .overlay {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 5, bottomLeadingRadius: 5, bottomTrailingRadius: 9, topTrailingRadius: 9
                    )
                    .strokeBorder(DSColor.onBookFill, lineWidth: DSStroke.regular)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                statusChip
                Text(title)
                    .dsTextStyle(.screenTitle)
                    .foregroundStyle(parts.titleColor.color)
                if let author {
                    Text(author)
                        .dsTextStyle(.body)
                        .foregroundStyle(parts.authorColor.color)
                }
                if let publisher {
                    Text(publisher)
                        .dsTextStyle(.note)
                        .foregroundStyle(parts.authorColor.color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(parts.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            BookCoverPalette.color(at: parts.paletteIndex), in: .rect(cornerRadius: parts.cornerRadius)
        )
        .accessibilityElement(children: .combine)
    }
}
