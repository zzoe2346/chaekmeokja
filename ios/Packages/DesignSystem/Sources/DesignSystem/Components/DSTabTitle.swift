import SwiftUI

/// 탭 큰 제목(서재, 내 문장, 해보기). 본명조 `brandTitle` 글자만 왼쪽 정렬로 그린다(SEO-227).
/// 시스템 `navigationTitle`만 쓰면 SF 글꼴이 되므로 큰 제목 자리(iOS 26 `ToolbarItemPlacement.largeTitle`)에 직접 그린다.
/// 자리는 시스템이 잡으므로 검색창이 보이거나 숨어도, 목록을 올리거나 당겨도 큰 제목과 같이 움직인다.
/// 접힌 작은 제목과 뒤로 가기 이름은 `navigationTitle`을 그대로 쓴다. 탭에 들어올 때 따로 움직이지 않는다.
private struct DSTabTitleModifier: ViewModifier {
    let title: String
    let isShown: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                if isShown {
                    ToolbarItem(placement: .largeTitle) {
                        DSTabTitleText(title: title)
                    }
                }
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
