import SwiftUI

/// 원형 체크(`design-system.md` "SelectRow", "ActionCard"). 고른 것은 `brand` 체크, 안 고른 것은 `control-off` 테두리.
/// 고르기·해본 것 표시가 모두 이 모양을 쓴다. 상태는 색이 아니라 모양(채운 체크와 빈 원)으로도 구분된다.
public struct DSCheckMark: View {
    let isOn: Bool
    let font: Font?

    /// `font`가 `nil`이면 둘레 글자 크기를 따른다(`Label` 아이콘 자리).
    public init(isOn: Bool, font: Font? = .title3) {
        self.isOn = isOn
        self.font = font
    }

    public var symbol: String { isOn ? "checkmark.circle.fill" : "circle" }

    public var color: DSColorToken { isOn ? .brand : .controlOff }

    public var body: some View {
        Image(systemName: symbol)
            .font(font)
            .foregroundStyle(color.color)
            // 빈 원과 체크가 바뀔 때 SF Symbols 효과로 바꾼다.
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}
