import SwiftUI

/// AI가 고르거나 만든 것에 붙이는 작은 꼬리표. 왼쪽에 초록 딱지("AI"), 오른쪽에 이름("추천", "제안").
/// 앱은 직접 쓰지 않고 `SelectRow`가 추천 문장 줄(`tagIsAI`)에 그린다. 이름은 앱이 넘기고, 딱지 글자는 어느 언어에서나 같아 여기 둔다.
struct DSAIBadge: View {
    /// 딱지 글자. 옮기지 않는 약어다.
    public static let mark = "AI"

    let label: String

    public init(label: String) {
        self.label = label
    }

    public var body: some View {
        HStack(spacing: DSSpacing.s1) {
            Text(Self.mark)
                .font(.caption2.weight(.bold))
                .foregroundStyle(DSColor.onBrand)
                .padding(.horizontal, DSSpacing.s1)
                .background(DSColor.brand, in: RoundedRectangle(cornerRadius: DSRadius.sm / 2))
            Text(label)
                .font(.caption)
                .foregroundStyle(DSColor.inkSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(label: label))
    }

    /// VoiceOver가 읽는 글자("AI 추천").
    public static func accessibilityText(label: String) -> String {
        "\(mark) \(label)"
    }
}
