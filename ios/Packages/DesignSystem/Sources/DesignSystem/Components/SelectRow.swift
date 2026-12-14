import SwiftUI

/// 되짚어 보기에서 남길 문장을 고르는 행. 이어진 문장 2개 이상이면 묶음 한 행이다.
/// 묶음은 문장마다 줄을 나누고, 문장 사이에 나누기 칸을 둔다(누르면 그 자리에서 나눔).
/// 화면 문구는 갖지 않는다. 앱이 `Copy`로 넘긴다.
public struct SelectRow: View {
    /// 앱이 넘기는 문구.
    public struct Copy: Sendable {
        /// VoiceOver 문구 끝에 붙는 선택 상태. `nil`이면 붙이지 않는다(선택됨 특성만).
        public let selected: String?
        public let unselected: String?
        /// 묶음 머리말("2문장 묶음"). 묶음일 때만 보인다.
        public let bundleLabel: String?
        /// 문장 사이 나누기 캡슐 글자.
        public let split: String
        /// VoiceOver 나누기 동작 이름, 문장 사이마다. `nil`이면 칸마다 `split`, 빈 배열이면 동작이 없다.
        public let cutActionTitles: [String]?
        /// 한 문장 행 위의 작은 꼬리표(추천, 직접 쓴 문장).
        public let tag: String?
        /// 꼬리표를 `DSAIBadge`로 그린다(왼쪽 "AI" 딱지). AI가 고른 추천 문장.
        public let tagIsAI: Bool
        /// VoiceOver 문구 전체. `nil`이면 꼬리표, 문장, 머리말, 상태를 잇는다.
        public let accessibilityLabel: String?
        /// 문장이 비었을 때(받는 중) 대신 보이는 글자.
        public let placeholder: String?

        public init(
            selected: String?,
            unselected: String?,
            bundleLabel: String?,
            split: String,
            cutActionTitles: [String]? = nil,
            tag: String? = nil,
            tagIsAI: Bool = false,
            accessibilityLabel: String? = nil,
            placeholder: String? = nil
        ) {
            self.selected = selected
            self.unselected = unselected
            self.bundleLabel = bundleLabel
            self.split = split
            self.cutActionTitles = cutActionTitles
            self.tag = tag
            self.tagIsAI = tagIsAI
            self.accessibilityLabel = accessibilityLabel
            self.placeholder = placeholder
        }
    }

    /// 뷰가 그리는 값.
    public struct Parts {
        public let checkSymbol: String
        public let text: String
        public let style: SentenceStyle
        /// 묶음일 때만 머리말.
        public let bundleLabel: String?
        /// 묶음일 때만 첫 나누기 칸.
        public let splitButton: DSPartAction?
        /// 문장 사이 나누기 칸, 사이마다 하나. 누르면 `onCut(칸 번호)`.
        public let cuts: [DSPartAction]
        /// 행을 누르면 고름과 풂이 바뀐다.
        public let rowTap: DSPartAction
        public let accessibilityText: String
        /// VoiceOver 사용자 지정 동작.
        public let accessibilityActions: [DSPartAction]
        /// 고른 행은 `brand-tint`, 아닌 행은 `surface` 바탕.
        public let background: DSColorToken
    }

    let sentences: [String]
    let isSelected: Bool
    let copy: Copy
    let style: SentenceStyle
    let onToggle: (@MainActor () -> Void)?
    let onCut: @MainActor (Int) -> Void
    /// 첫 나누기 캡슐의 자리(전역 좌표)를 알린다. 코치마크가 가리킨다. 고른 묶음에서만 부른다.
    let onFirstCutFrame: (@MainActor (CGRect) -> Void)?

    /// `onToggle`이 `nil`이면 행이 누르기를 받지 않는다(메뉴 라벨처럼 바깥이 받을 때).
    public init(
        sentences: [String],
        isSelected: Bool,
        copy: Copy,
        style: SentenceStyle = .body,
        onToggle: (@MainActor () -> Void)?,
        onCut: @escaping @MainActor (Int) -> Void = { _ in },
        onFirstCutFrame: (@MainActor (CGRect) -> Void)? = nil
    ) {
        self.sentences = sentences
        self.isSelected = isSelected
        self.copy = copy
        self.style = style
        self.onToggle = onToggle
        self.onCut = onCut
        self.onFirstCutFrame = onFirstCutFrame
    }

    /// VoiceOver가 읽는 문구.
    public static func accessibilityText(sentences: [String], isSelected: Bool, copy: Copy) -> String {
        if let label = copy.accessibilityLabel { return label }
        let text = sentences.joined(separator: " ")
        var pieces = [
            copy.tag.map { copy.tagIsAI ? DSAIBadge.accessibilityText(label: $0) : $0 },
            text.isEmpty ? copy.placeholder : text,
        ].compactMap { $0 }.filter { !$0.isEmpty }
        if sentences.count >= 2, let bundle = copy.bundleLabel { pieces.append(bundle) }
        if let state = isSelected ? copy.selected : copy.unselected { pieces.append(state) }
        return pieces.joined(separator: ", ")
    }

    public var parts: Parts {
        let isBundle = sentences.count >= 2
        let onCut = onCut
        let cuts = (0..<max(sentences.count - 1, 0)).map { gap in
            DSPartAction(title: copy.split) { onCut(gap) }
        }
        let actions: [DSPartAction] =
            if let titles = copy.cutActionTitles {
                zip(titles, cuts).map { title, cut in DSPartAction(title: title, perform: cut.perform) }
            } else {
                cuts
            }
        let label = Self.accessibilityText(sentences: sentences, isSelected: isSelected, copy: copy)
        return Parts(
            checkSymbol: DSCheckMark(isOn: isSelected).symbol,
            text: sentences.joined(separator: " "),
            style: style,
            bundleLabel: isBundle ? copy.bundleLabel : nil,
            splitButton: cuts.first,
            cuts: cuts,
            rowTap: DSPartAction(title: label, perform: onToggle ?? {}),
            accessibilityText: label,
            accessibilityActions: actions,
            background: isSelected ? .brandTint : .surface
        )
    }

    /// 체크 칸 폭. 묶음의 둘째 줄부터는 같은 폭을 비워 문장 첫 글자를 맞춘다.
    private static let checkColumnWidth: CGFloat = 22

    public var body: some View {
        let parts = parts
        Group {
            if sentences.count >= 2 {
                bundle(parts)
            } else if let onToggle {
                Button(action: onToggle) { single(parts) }
                    .buttonStyle(.plain)
            } else {
                single(parts)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.accessibilityText)
        .accessibilityAddTraits(traits)
        // 바깥이 누르기를 받는 행(메뉴 라벨)에는 기본 동작을 달지 않는다. 달면 두 번 탭이 빈 동작으로 간다.
        .modifier(DefaultAccessibilityAction(perform: onToggle))
        .accessibilityActions {
            ForEach(parts.accessibilityActions.indices, id: \.self) { index in
                let action = parts.accessibilityActions[index]
                Button(action.title, action: action.perform)
            }
        }
    }

    private var traits: AccessibilityTraits {
        switch (onToggle != nil, isSelected) {
        case (true, true): [.isButton, .isSelected]
        case (true, false): .isButton
        case (false, true): .isSelected
        case (false, false): []
        }
    }

    /// 한 문장 행.
    private func single(_ parts: Parts) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            DSCheckMark(isOn: isSelected, font: nil)
                .frame(width: Self.checkColumnWidth)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                if let tag = copy.tag {
                    if copy.tagIsAI {
                        DSAIBadge(label: tag)
                    } else {
                        Text(tag).font(.caption).foregroundStyle(DSColor.inkSecondary)
                    }
                }
                // 문장은 끝까지 보인다.
                if parts.text.isEmpty, let placeholder = copy.placeholder {
                    Text(placeholder).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
                } else {
                    Text(parts.text)
                        .sentenceStyle(style)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s3)
        .frame(minHeight: DSSpacing.tapMin)
        .background(parts.background.color, in: .rect(cornerRadius: DSRadius.md))
        .contentShape(.rect)
    }

    /// 묶음 행: 체크 하나, 위에 머리말, 문장 사이 나누기 칸.
    private func bundle(_ parts: Parts) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            if let bundleLabel = parts.bundleLabel {
                Text(bundleLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DSColor.brand)
                    .padding(.leading, Self.checkColumnWidth + DSSpacing.s3)
            }
            ForEach(Array(sentences.enumerated()), id: \.offset) { offset, text in
                Button {
                    parts.rowTap.perform()
                } label: {
                    HStack(alignment: .top, spacing: DSSpacing.s3) {
                        if offset == 0 {
                            DSCheckMark(isOn: isSelected, font: nil)
                                .frame(width: Self.checkColumnWidth)
                        } else {
                            Color.clear.frame(width: Self.checkColumnWidth, height: 1)
                        }
                        Text(text)
                            .sentenceStyle(style)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if offset < parts.cuts.count {
                    cutGap(parts.cuts[offset], reportsFrame: offset == 0)
                }
            }
        }
        .padding(DSSpacing.s3)
        .background(parts.background.color, in: .rect(cornerRadius: DSRadius.md))
    }

    /// 고른 묶음은 점선 가운데 나누기 캡슐(44pt), 고르지 않은 묶음은 끊기지 않은 옅은 점선만 좁게 둔다.
    /// 고르기가 바뀌어도 뷰 구조는 그대로 두고 높이, 투명도, 크기만 바꾼다. 줄이 움직이는 동안
    /// 조각이 따로 나타나거나 옛 자리에 남지 않게.
    /// `reportsFrame`: 나누기 캡슐(점선 줄 전체가 아니라 버튼 모양)의 자리를 `onFirstCutFrame`으로 알린다.
    private func cutGap(_ cut: DSPartAction, reportsFrame: Bool) -> some View {
        Button(action: cut.perform) {
            ZStack {
                dashed
                    .opacity(isSelected ? 1 : 0.5)
                Label(cut.title, systemImage: "scissors")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.brand)
                    .padding(.horizontal, DSSpacing.s3)
                    .padding(.vertical, DSSpacing.s1)
                    .background(DSColor.surface, in: Capsule())
                    .overlay(Capsule().stroke(DSColor.brand, lineWidth: DSStroke.hairline))
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .global)
                    } action: { frame in
                        if reportsFrame, isSelected { onFirstCutFrame?(frame) }
                    }
                    .padding(.horizontal, DSSpacing.s2)
                    .background(isSelected ? DSColor.brandTint : DSColor.surface)
                    .opacity(isSelected ? 1 : 0)
                    .scaleEffect(isSelected ? 1 : 0.6)
            }
            .frame(height: isSelected ? DSSpacing.tapMin : DSSpacing.s2 * 2 + 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var dashed: some View {
        DashedLine()
            .stroke(DSColor.brand.opacity(0.5), style: StrokeStyle(lineWidth: DSStroke.hairline, dash: [3, 3]))
            .frame(height: 1)
    }
}

/// `perform`이 있을 때만 VoiceOver 기본 동작을 단다.
private struct DefaultAccessibilityAction: ViewModifier {
    let perform: (@MainActor () -> Void)?

    func body(content: Content) -> some View {
        if let perform {
            content.accessibilityAction { perform() }
        } else {
            content
        }
    }
}

/// 가로 점선.
private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
