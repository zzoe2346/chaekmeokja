import SwiftUI

/// 서재 책장의 선반 막대 하나. 표지 줄 바로 아래에 깐다. 따뜻한 나무색 면과 아래 두께(`shelfEdge`)로 된다.
/// 다크에서도 두께가 보이게 그림자가 아니라 면으로 그린다.
public struct BookShelfPlank: View {
    /// 막대 두께.
    public static let height: CGFloat = 10
    /// 아래 두께.
    public static let edge: CGFloat = 3
    static let radius: CGFloat = 3

    public init() {}

    public var body: some View {
        RoundedRectangle(cornerRadius: Self.radius)
            .fill(DSColor.shelf)
            .frame(height: Self.height)
            .background(alignment: .bottom) {
                RoundedRectangle(cornerRadius: Self.radius)
                    .fill(DSColor.shelfEdge)
                    .frame(height: Self.height)
                    .offset(y: Self.edge)
            }
            .padding(.bottom, Self.edge)
            .accessibilityHidden(true)
    }
}
