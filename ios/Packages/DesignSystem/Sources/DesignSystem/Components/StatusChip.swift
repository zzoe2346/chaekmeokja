import SwiftUI

/// 상태를 짧게 알리는 캡슐 칩. 서재 "이어서 하기"와 책 상세 머리가 쓴다(`design-system.md` "StatusChip").
public struct StatusChip: View {
    public struct Parts: Equatable {
        public let text: String
        public let foreground: DSColorToken
        public let background: DSColorToken
        public let horizontalPadding: CGFloat
        public let verticalPadding: CGFloat
    }

    let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var parts: Parts {
        Parts(
            text: text,
            foreground: .brand,
            background: .brandTint,
            horizontalPadding: DSSpacing.s2,
            verticalPadding: DSSpacing.s1
        )
    }

    public var body: some View {
        let parts = parts
        Text(parts.text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(parts.foreground.color)
            .padding(.horizontal, parts.horizontalPadding)
            .padding(.vertical, parts.verticalPadding)
            .background(parts.background.color, in: .capsule)
    }
}
