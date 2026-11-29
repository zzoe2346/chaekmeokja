import SwiftUI

/// 화면 아래 고정 버튼 자리. 위에서부터 안내 글(선택), 주요 버튼, 글자 버튼(선택) 순서로 쌓는다.
/// 흐름 안의 결정(다음, 해봤어요, 마치기)은 모두 이 자리에 둔다.
///
/// 좌우와 아래 여백은 이 부품이 정한다. 화면은 여백을 따로 주지 않고 `.dsBottomBar { }`로 쓴다.
public struct DSBottomBar<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    /// 쌓인 것 사이 간격.
    public static var spacing: CGFloat { DSSpacing.s2 }
    /// 좌우 여백.
    public static var horizontalPadding: CGFloat { DSSpacing.s4 }
    /// 위 여백. 스크롤 가장자리 효과가 버튼 위를 흐리게 덮을 자리다.
    public static var topPadding: CGFloat { DSSpacing.s2 }
    /// 아래 여백. 홈 표시줄 위 안전 영역에 더한다.
    public static var bottomPadding: CGFloat { DSSpacing.s2 }

    public var body: some View {
        VStack(spacing: Self.spacing) {
            content
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.top, Self.topPadding)
        .padding(.bottom, Self.bottomPadding)
    }
}

/// 바 안의 안내 글. 버튼 바로 위에 두는 한 줄 설명(왜 누를 수 없는지, 누르면 무엇이 일어나는지).
public struct DSBottomBarNote: View {
    let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .dsTextStyle(.note)
            .foregroundStyle(DSColor.inkSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    /// 화면 아래 고정 버튼 자리. 바 배경은 깔지 않고 iOS 26 스크롤 가장자리 효과로 밑을 지나는 글자를 흐린다.
    public func dsBottomBar(@ViewBuilder _ content: () -> some View) -> some View {
        let bar = DSBottomBar(content: content)
        return safeAreaBar(edge: .bottom) { bar }
    }

    /// 바 안의 내용(에러 문구, 안내 글)이 `value`를 따라 생기고 없어질 때 버튼이 툭 밀리지 않고 움직인다.
    /// 바뀌는 글에는 `.transition(DSTransition.fade)`를 붙인다.
    public func dsBottomBar(animating value: some Equatable, @ViewBuilder _ content: () -> some View) -> some View {
        let bar = DSBottomBar(content: content).dsAnimation(value: value)
        return safeAreaBar(edge: .bottom) { bar }
    }
}
