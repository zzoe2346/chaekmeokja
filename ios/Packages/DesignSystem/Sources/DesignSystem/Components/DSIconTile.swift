import SwiftUI

/// 화면 머리에 두는 정사각 아이콘 판. 둥근 모서리 바탕 위에 심볼이나 그림 하나를 가운데 둔다.
/// 로그인, 업데이트 필요, 알림 묻기가 같이 쓴다. 심볼 색은 `brand`, 바탕은 기본 `brand-tint`.
/// 꾸밈이라 VoiceOver는 읽지 않는다.
public struct DSIconTile<Content: View>: View {
    let size: CGFloat
    let background: Color
    let content: Content

    public init(size: CGFloat, background: Color = DSColor.brandTint, @ViewBuilder content: () -> Content) {
        self.size = size
        self.background = background
        self.content = content()
    }

    public var body: some View {
        content
            .foregroundStyle(DSColor.brand)
            .frame(width: size, height: size)
            .background(background, in: .rect(cornerRadius: DSRadius.lg))
            .accessibilityHidden(true)
    }
}
