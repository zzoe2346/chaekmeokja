import SwiftUI

/// 고른 문장에서 나온 해보기 하나. `isSelected`가 `nil`이면 해보기 목록용(체크 없음, `surface` 면)이다.
/// 해보기 제안(S10)은 머리말 없이, 출처 문장 여러 개와 문구 고치기 버튼을 붙여 쓴다.
public struct ActionCard: View {
    public struct Parts {
        /// `nil`이면 머리말을 그리지 않는다(해보기 제안, 화면 제목이 같은 말을 한다).
        public let header: String?
        public let phrase: String
        /// 큰따옴표로 감싼 첫 출처 문장.
        public let quotedSource: String
        /// 큰따옴표로 감싼 출처 문장 모두. 해보기 하나가 문장 여러 개에서 나올 수 있다.
        public let quotedSources: [String]
        public let surface: DSColorToken
        /// 고르는 카드만 값이 있다.
        public let checkSymbol: String?
        /// 고르는 카드만 누를 수 있다.
        public let tap: DSPartAction?
        /// 문구 고치기. 고칠 수 있는 카드만 값이 있다.
        public let edit: DSPartAction?
    }

    /// 앱이 넘기는 문구.
    public struct Copy: Sendable {
        /// 문구 고치기 버튼의 VoiceOver 이름.
        public let edit: String
        /// 고르는 카드의 VoiceOver 상태.
        public let selected: String
        public let unselected: String

        public init(edit: String, selected: String, unselected: String) {
            self.edit = edit
            self.selected = selected
            self.unselected = unselected
        }
    }

    let header: String?
    let phrase: String
    let sourceSentences: [String]
    let isSelected: Bool?
    let copy: Copy
    let onToggle: @MainActor () -> Void
    let onEdit: (@MainActor () -> Void)?

    public init(
        header: String?,
        phrase: String,
        sourceSentences: [String],
        isSelected: Bool?,
        copy: Copy,
        onToggle: @escaping @MainActor () -> Void = {},
        onEdit: (@MainActor () -> Void)? = nil
    ) {
        self.header = header
        self.phrase = phrase
        self.sourceSentences = sourceSentences
        self.isSelected = isSelected
        self.copy = copy
        self.onToggle = onToggle
        self.onEdit = onEdit
    }

    public var parts: Parts {
        let check: String? = isSelected.map { $0 ? "checkmark.circle.fill" : "circle" }
        let state = isSelected.map { ", " + ($0 ? copy.selected : copy.unselected) } ?? ""
        let quoted = sourceSentences.map { "\u{201C}\($0)\u{201D}" }
        let spoken = ([header].compactMap { $0 } + [phrase] + sourceSentences).joined(separator: ", ")
        return Parts(
            header: header,
            phrase: phrase,
            quotedSource: quoted.first ?? "",
            quotedSources: quoted,
            surface: isSelected == true ? .brandTint : .surface,
            checkSymbol: check,
            tap: isSelected == nil ? nil : DSPartAction(title: spoken + state, perform: onToggle),
            edit: onEdit.map { DSPartAction(title: copy.edit, perform: $0) }
        )
    }

    public var body: some View {
        let parts = parts
        HStack(alignment: .top, spacing: DSSpacing.s2) {
            main(parts)
            if let edit = parts.edit {
                Button(action: edit.perform) {
                    Image(systemName: "pencil")
                        .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                }
                .accessibilityLabel(edit.title)
            }
        }
        .padding(.trailing, parts.edit == nil ? 0 : DSSpacing.s1)
        .frame(minHeight: DSSpacing.tapMin)
        .background(parts.surface.color, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    @ViewBuilder
    private func main(_ parts: Parts) -> some View {
        // 카드 끝 → 원 16pt(아래 padding), 원 → 글자 `DSCheckMark.textGap`.
        let content = HStack(alignment: .top, spacing: DSCheckMark.textGap) {
            if parts.checkSymbol != nil {
                DSCheckMark(isOn: isSelected == true)
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                if let header = parts.header {
                    Text(header)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.brand)
                }
                SentenceText(parts.phrase, textStyle: .headline, weight: .semibold, color: .ink)
                // 출처는 문장 본문이라 본명조(`sentence-footnote`).
                ForEach(Array(parts.quotedSources.enumerated()), id: \.offset) { _, source in
                    SentenceText(source, style: .footnote, color: .inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DSSpacing.s4)
        .contentShape(.rect)

        if let tap = parts.tap {
            Button(action: tap.perform) { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tap.title)
                .accessibilityAddTraits(isSelected == true ? [.isButton, .isSelected] : .isButton)
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
}
