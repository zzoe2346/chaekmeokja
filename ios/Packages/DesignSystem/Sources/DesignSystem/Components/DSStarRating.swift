import SwiftUI

/// 울림 단계 고르기. 누르기만 한다(끌지 않는다). 모양은 둘이다.
/// - `.buttons`: 단계 버튼 다섯 개. 버튼마다 위에 그 단계만큼 별(1~5개), 아래에 단계 이름. 고른 버튼은 강조색 면(되짚어 보기).
/// - `.stars`: 별 다섯 개 한 줄과 옆에 고른 단계 이름(★★★☆☆ 스며듦). 별마다 누르는 칸 44pt(문장 상세).
/// 같은 버튼을 다시 누르면 그 단계로 `onSelect`를 다시 부른다. 지울지 말지는 화면이 정한다.
/// 다섯 단계 모두 같은 색이다. 마지막 단계(인생문장)도 따로 칠하지 않는다.
public struct DSStarRating: View {
    /// 모양.
    public enum Style: Sendable {
        case buttons
        case stars
    }

    private static let minHeight: CGFloat = 52
    private static let starSize: CGFloat = 9

    let levels: [DSLevelSlider.Level]
    let selection: Int?
    let style: Style
    let accessibilityLabel: String
    let onSelect: @MainActor (Int) -> Void

    /// - Parameters:
    ///   - levels: 단계 이름과 뜻. 버튼 개수가 된다.
    ///   - selection: 고른 단계(1부터). nil이면 고른 버튼이 없다.
    ///   - accessibilityLabel: VoiceOver 묶음 이름(예: 울림).
    ///   - onSelect: 버튼을 눌렀을 때.
    public init(
        levels: [DSLevelSlider.Level], selection: Int?, style: Style = .buttons, accessibilityLabel: String,
        onSelect: @escaping @MainActor (Int) -> Void
    ) {
        self.levels = levels
        self.selection = selection
        self.style = style
        self.accessibilityLabel = accessibilityLabel
        self.onSelect = onSelect
    }

    public var body: some View {
        Group {
            switch style {
            case .buttons:
                HStack(spacing: DSSpacing.s1) {
                    ForEach(Array(levels.enumerated()), id: \.offset) { offset, level in
                        button(value: offset + 1, level: level)
                    }
                }
            case .stars:
                starRow
            }
        }
        .dsAnimation(DSMotion.press, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func button(value: Int, level: DSLevelSlider.Level) -> some View {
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

    /// 별 다섯 개 한 줄. 고른 단계까지 채운 별, 옆에 단계 이름.
    private var starRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(levels.enumerated()), id: \.offset) { offset, level in
                let value = offset + 1
                let isOn = (selection ?? 0) >= value
                Button {
                    onSelect(value)
                } label: {
                    Image(systemName: isOn ? "star.fill" : "star")
                        .font(.title2)
                        .foregroundStyle(isOn ? DSColor.brand : DSColor.controlOff)
                        .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(level.name)
                .accessibilityHint(level.meaning)
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
            if let selection, levels.indices.contains(selection - 1) {
                Text(levels[selection - 1].name)
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.brand)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, DSSpacing.s2)
                    .transition(DSTransition.fade)
            }
        }
        // 첫 별의 누르는 칸 안쪽 여백만큼 당겨 별이 칸 왼쪽 글자와 맞게.
        .padding(.leading, -DSSpacing.s2)
    }
}
