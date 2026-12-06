import SwiftUI

/// 앱 이름 글자 "인생문장". 본명조 900 24pt로 앱 아이콘·로고와 같은 굵기다. 글꼴 파일에는 이 네 글자만 들어 있다.
/// 홈 탭 윗줄 왼쪽 `ToolbarItem`에 둔다(제목은 `.toolbar(removing: .title)`로 뺀다). 다른 탭의 큰 제목(`.tabTitle`)과 같은 자리다.
public struct AppWordmark: View {
    let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(DSFont.serif(.black, size: 24, relativeTo: .title2))
            .foregroundStyle(DSColor.ink)
            .lineLimit(1)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
