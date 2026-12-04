import SwiftUI

/// 울림 단계 버튼 다섯 개. 버튼마다 위에 그 단계만큼 별(1~5개), 아래에 단계 이름을 둔다.
/// 누르기만 한다(끌지 않는다). 고른 버튼은 강조색 면이다.
/// 같은 버튼을 다시 누르면 그 단계로 `onSelect`를 다시 부른다. 지울지 말지는 화면이 정한다.
/// 다섯 단계 모두 같은 색이다. 마지막 단계(인생문장)도 따로 칠하지 않는다.
public struct DSStarRating: View {
    /// 단계 하나의 이름과 뜻.
    public struct Level: Equatable, Sendable {
        public let name: String
        public let meaning: String

        public init(name: String, meaning: String) {
            self.name = name
            self.meaning = meaning
        }
    }

    private static let minHeight: CGFloat = 52
    private static let starSize: CGFloat = 9

    let levels: [Level]
    let selection: Int?
    let accessibilityLabel: String
    let onSelect: @MainActor (Int) -> Void

    /// - Parameters:
    ///   - levels: 단계 이름과 뜻. 버튼 개수가 된다.
    ///   - selection: 고른 단계(1부터). nil이면 고른 버튼이 없다.
    ///   - accessibilityLabel: VoiceOver 묶음 이름(예: 울림).
    ///   - onSelect: 버튼을 눌렀을 때.
    public init(
        levels: [Level], selection: Int?, accessibilityLabel: String,
        onSelect: @escaping @MainActor (Int) -> Void
    ) {
        self.levels = levels
        self.selection = selection
        self.accessibilityLabel = accessibilityLabel
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(spacing: DSSpacing.s1) {
            ForEach(Array(levels.enumerated()), id: \.offset) { offset, level in
                button(value: offset + 1, level: level)
            }
        }
        .dsAnimation(DSMotion.press, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func button(value: Int, level: Level) -> some View {
        let isOn = selection == value
        return Button {
            onSelect(value)
        } label: {
            VStack(spacing: DSSpacing.s1) {
                HStack(spacing: 0) {
                    ForEach(0..<value, id: \.self) { _ in
                        Image(systemName: "star.fill")
                            .font(.system(size: Self.starSize))
                    }
                }
                .foregroundStyle(isOn ? DSColor.onBrand : DSColor.brand)
                .accessibilityHidden(true)
                Text(level.name)
                    .dsTextStyle(.meta)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(isOn ? DSColor.onBrand : DSColor.ink)
            }
            .padding(.horizontal, DSSpacing.s1)
            .frame(maxWidth: .infinity, minHeight: Self.minHeight)
            .background(isOn ? DSColor.brand : DSColor.surfaceSunken, in: .rect(cornerRadius: DSRadius.md))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(level.name)
        .accessibilityHint(level.meaning)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
