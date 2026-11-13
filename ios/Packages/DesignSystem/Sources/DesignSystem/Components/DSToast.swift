import SwiftUI

/// 화면 아래에 잠깐 뜨는 안내 띠. 캡슐 유리 면, 왼쪽 글, 오른쪽에 버튼을 붙일 수 있다(실행 취소, 닫기).
/// 설정, 계정 지우기, 해보기 목록이 같이 쓴다. 읽어 주기와 저절로 닫기는 쓰는 화면이 정한다.
public struct DSToast<Trailing: View>: View {
    let text: String
    let trailing: Trailing

    public init(_ text: String, @ViewBuilder trailing: () -> Trailing) {
        self.text = text
        self.trailing = trailing()
    }

    /// 띠 최소 높이. 글자를 키우면 더 커진다.
    public static var minHeight: CGFloat { 52 }

    public var body: some View {
        HStack(spacing: DSSpacing.s2) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DSColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.leading, DSSpacing.s5)
        .padding(.trailing, DSSpacing.s2)
        .frame(maxWidth: .infinity, minHeight: Self.minHeight)
        .background(.regularMaterial, in: Capsule())
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s2)
        .accessibilityElement(children: .contain)
    }
}

extension DSToast where Trailing == EmptyView {
    /// 글만 있는 띠.
    public init(_ text: String) {
        self.init(text) { EmptyView() }
    }
}
