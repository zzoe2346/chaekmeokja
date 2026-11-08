import SwiftUI

/// 되짚어 보기에서 남길 문장을 고르는 행. 이어진 문장 2개 이상이면 묶음 한 행이다.
public struct SelectRow: View {
    /// 뷰가 그리는 값.
    public struct Parts {
        public let checkSymbol: String
        public let text: String
        public let style: SentenceStyle
        /// 묶음일 때만 "N문장 묶음".
        public let bundleLabel: String?
        /// 묶음일 때만 "나누기" 버튼.
        public let splitButton: DSPartAction?
        /// 행 전체를 누르면 고름과 풂이 바뀐다.
        public let rowTap: DSPartAction
        public let accessibilityText: String
        /// VoiceOver 사용자 지정 동작. 묶음이면 "나누기".
        public let accessibilityActions: [DSPartAction]
        /// 선택된 묶음만 `brand-tint` 바탕.
        public let background: DSColorToken?
    }

    let sentences: [String]
    let isSelected: Bool
    let onToggle: @MainActor () -> Void
    let onSplit: @MainActor () -> Void

    public init(
        sentences: [String],
        isSelected: Bool,
        onToggle: @escaping @MainActor () -> Void,
        onSplit: @escaping @MainActor () -> Void = {}
    ) {
        self.sentences = sentences
        self.isSelected = isSelected
        self.onToggle = onToggle
        self.onSplit = onSplit
    }

    /// VoiceOver가 읽는 문구. 문장 뒤에 선택 상태를 붙인다.
    public static func accessibilityText(sentences: [String], isSelected: Bool) -> String {
        let state = isSelected ? "선택됨" : "선택 안 됨"
        let bundle = sentences.count >= 2 ? ", \(sentences.count)문장 묶음" : ""
        return "\(sentences.joined(separator: " "))\(bundle), \(state)"
    }

    public var parts: Parts {
        let isBundle = sentences.count >= 2
        let split = isBundle ? DSPartAction(title: "나누기", perform: onSplit) : nil
        let label = Self.accessibilityText(sentences: sentences, isSelected: isSelected)
        return Parts(
            checkSymbol: isSelected ? "checkmark.circle.fill" : "circle",
            text: sentences.joined(separator: " "),
            style: isSelected ? .sentence : .sentenceMuted,
            bundleLabel: isBundle ? "\(sentences.count)문장 묶음" : nil,
            splitButton: split,
            rowTap: DSPartAction(title: label, perform: onToggle),
            accessibilityText: label,
            accessibilityActions: split.map { [$0] } ?? [],
            background: isBundle && isSelected ? .brandTint : nil
        )
    }

    public var body: some View {
        let parts = parts
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s3) {
                Image(systemName: parts.checkSymbol)
                    .font(.title3)
                    .foregroundStyle(isSelected ? DSColor.action : DSColor.controlOff)
                Text(parts.text)
                    .sentenceStyle(parts.style)
                    .foregroundStyle(isSelected ? DSColor.ink : DSColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let bundleLabel = parts.bundleLabel, let split = parts.splitButton {
                HStack {
                    Text(bundleLabel)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.brand)
                    Spacer(minLength: DSSpacing.s2)
                    Button(action: split.perform) {
                        // 테두리 캡슐은 작게 그리고, 누르는 곳은 44pt로 넓힌다.
                        Text(split.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DSColor.brand)
                            .padding(.horizontal, DSSpacing.s3)
                            .padding(.vertical, DSSpacing.s1)
                            .overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))
                            .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.leading, DSSpacing.s6 + DSSpacing.s3)
            }
        }
        .padding(.vertical, DSSpacing.s2)
        .padding(.horizontal, parts.bundleLabel == nil ? 0 : DSSpacing.s2)
        .frame(minHeight: DSSpacing.tapMin)
        .background {
            if let background = parts.background {
                RoundedRectangle(cornerRadius: DSRadius.md).fill(background.color)
            }
        }
        .contentShape(.rect)
        .onTapGesture { parts.rowTap.perform() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.accessibilityText)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { parts.rowTap.perform() }
        .accessibilityActions {
            ForEach(parts.accessibilityActions.indices, id: \.self) { index in
                let action = parts.accessibilityActions[index]
                Button(action.title, action: action.perform)
            }
        }
    }
}
