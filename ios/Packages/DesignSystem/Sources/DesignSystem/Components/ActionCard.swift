import SwiftUI

/// 고른 문장에서 나온 해보기 하나. `isSelected`가 `nil`이면 해보기 목록용(체크 없음, `surface` 면)이다.
public struct ActionCard: View {
    public struct Parts {
        public let header: String
        public let phrase: String
        /// 큰따옴표로 감싼 출처 문장.
        public let quotedSource: String
        public let surface: DSColorToken
        /// 고르는 카드만 값이 있다.
        public let checkSymbol: String?
        /// 고르는 카드만 누를 수 있다.
        public let tap: DSPartAction?
    }

    let phrase: String
    let sourceSentence: String
    let isSelected: Bool?
    let onToggle: @MainActor () -> Void

    public init(
        phrase: String, sourceSentence: String, isSelected: Bool?, onToggle: @escaping @MainActor () -> Void = {}
    ) {
        self.phrase = phrase
        self.sourceSentence = sourceSentence
        self.isSelected = isSelected
        self.onToggle = onToggle
    }

    public var parts: Parts {
        let check: String? = isSelected.map { $0 ? "checkmark.circle.fill" : "circle" }
        let state = isSelected.map { $0 ? ", 선택됨" : ", 선택 안 됨" } ?? ""
        return Parts(
            header: "오늘 해볼 것",
            phrase: phrase,
            quotedSource: "\u{201C}\(sourceSentence)\u{201D}",
            surface: isSelected == true ? .brandTint : .surface,
            checkSymbol: check,
            tap: isSelected == nil
                ? nil : DSPartAction(title: "오늘 해볼 것, \(phrase), \(sourceSentence)\(state)", perform: onToggle)
        )
    }

    public var body: some View {
        let parts = parts
        let content = HStack(alignment: .top, spacing: DSSpacing.s3) {
            if let check = parts.checkSymbol {
                Image(systemName: check)
                    .font(.title3)
                    .foregroundStyle(isSelected == true ? DSColor.brand : DSColor.controlOff)
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(parts.header)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.brand)
                Text(parts.phrase)
                    .font(.headline)
                    .foregroundStyle(DSColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(parts.quotedSource)
                    .font(.caption)
                    .foregroundStyle(DSColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DSSpacing.s4)
        .frame(minHeight: DSSpacing.tapMin)
        .background(parts.surface.color, in: .rect(cornerRadius: DSRadius.lg))

        if let tap = parts.tap {
            Button(action: tap.perform) { content.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tap.title)
                .accessibilityAddTraits(.isButton)
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
}
