import SwiftUI

/// 탭 큰 제목(서재, 내 문장, 해보기). 본명조 `brandTitle` 글자만 윗줄 왼쪽에 그린다(SEO-227, SEO-252).
/// 시스템 큰 제목 자리는 윗줄 아래에 한 줄을 더 차지해 내용이 내려가므로 쓰지 않는다. 윗줄(`.inline`)만 두고
/// 가운데 작은 제목은 숨긴다. `navigationTitle`은 그대로 두어 뒤로 가기 이름으로 쓴다.
/// 툴바 항목의 유리 배경은 제목에서 끈다. 글자 둘레에 흐린 테두리가 보이지 않는다.
private struct DSTabTitleModifier: ViewModifier {
    let title: String
    let isShown: Bool

    func body(content: Content) -> some View {
        if isShown {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(removing: .title)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        DSTabTitleText(title: title)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        } else {
            content
        }
    }
}

/// 큰 제목 글자. 컴포넌트 보기도 이것을 그린다.
struct DSTabTitleText: View {
    let title: String

    var body: some View {
        Text(title)
            .dsTextStyle(.brandTitle)
            .foregroundStyle(DSColor.ink)
            .lineLimit(1)
            // 윗줄 항목은 글자 크기만큼 자리를 받는다. 넓이를 정하지 않으면 툴바가 좁게 잡아 글자가 잘린다.
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// 탭 첫 화면의 큰 제목. 단계(불러오는 중, 실패, 빈 상태, 내용)를 담는 바깥 뷰에 붙여 모든 단계에서 같은 자리에 둔다.
    /// `isShown`이 거짓이면(책 상세에서 연 목록처럼 작은 제목만 쓰는 화면) 그리지 않는다.
    public func tabTitle(_ title: String, isShown: Bool = true) -> some View {
        modifier(DSTabTitleModifier(title: title, isShown: isShown))
    }
}
