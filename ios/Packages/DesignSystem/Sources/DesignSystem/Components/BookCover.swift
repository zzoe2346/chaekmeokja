import SwiftUI

/// 책 제목으로 만든 색 표지. 표지 사진은 쓰지 않는다. 색은 `BookCoverPalette`에서 책마다 늘 같다.
public struct BookCover: View {
    let title: String
    let paletteIndex: Int

    public init(title: String, paletteIndex: Int) {
        self.title = title
        self.paletteIndex = paletteIndex
    }

    public var body: some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(4)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 10)
            .frame(width: 92, height: 132, alignment: .topLeading)
            .background(
                BookCoverPalette.color(at: paletteIndex),
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 5, bottomLeadingRadius: 5, bottomTrailingRadius: 9, topTrailingRadius: 9)
            )
    }
}
