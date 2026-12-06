import SwiftUI

/// 목록 안의 해보기 한 줄. 왼쪽 원형 체크(누르면 해봄/안 해봄), 오른쪽 문구와 메타.
/// 해보기 목록, 책의 해보기, 문장 상세의 해보기가 같이 쓴다.
///
/// 줄을 누르면 `onOpen`, 체크를 누르면 `onToggle`. 둘 다 버튼이라 누르는 동안 눌린 모양이 보인다.
/// `onToggle`이 `nil`이면 체크는 상태만 보인다.
public struct DSActionRow: View {
    /// 출처 문장. 지운 문장 안내처럼 문장이 아닌 글은 `isSentence: false`로 시스템 글꼴로 쓴다.
    public struct Source: Equatable, Sendable {
        public let text: String
        public let isSentence: Bool

        public init(_ text: String, isSentence: Bool = true) {
            self.text = text
            self.isSentence = isSentence
        }
    }

    /// 체크 칸의 문구. 앱은 카탈로그 키로 넘긴다.
    public struct Copy: Equatable, Sendable {
        public let markDone: String
        public let markedDone: String

        public init(markDone: String, markedDone: String) {
            self.markDone = markDone
            self.markedDone = markedDone
        }
    }

    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        public let titleColor: DSColorToken
        public let isStruck: Bool
        public let metaColor: DSColorToken
        public let toggleLabel: String
    }

    let title: String
    let isDone: Bool
    let source: Source?
    let leadingMeta: String?
    let trailingMeta: String?
    let copy: Copy
    let onToggle: (@MainActor () -> Void)?
    let onOpen: (@MainActor () -> Void)?

    /// 보이는 원의 짧은 변. 누르는 칸을 44pt로 넓히는 데 쓴다.
    @State private var markSide: CGFloat = 0

    public init(
        title: String, isDone: Bool, source: Source? = nil, leadingMeta: String? = nil, trailingMeta: String? = nil,
        copy: Copy, onToggle: (@MainActor () -> Void)? = nil, onOpen: (@MainActor () -> Void)? = nil
    ) {
        self.title = title
        self.isDone = isDone
        self.source = source
        self.leadingMeta = leadingMeta
        self.trailingMeta = trailingMeta
        self.copy = copy
        self.onToggle = onToggle
        self.onOpen = onOpen
    }

    public var parts: Parts {
        Parts(
            titleColor: isDone ? .inkSecondary : .ink, isStruck: isDone, metaColor: .inkTertiary,
            toggleLabel: isDone ? copy.markedDone : copy.markDone)
    }

    public var body: some View {
        let parts = parts
        // 원은 줄 맨 앞(카드 끝 → 원은 카드 안쪽 여백 16pt), 원 → 문구는 `DSCheckMark.textGap`.
        // 누르는 칸은 자리를 차지하지 않고 원 둘레 여백까지 넓혀 44pt를 지킨다.
        HStack(alignment: .top, spacing: DSCheckMark.textGap) {
            check(parts)
            content(parts)
        }
        .padding(.vertical, DSSpacing.s1)
        // 체크하면 줄 긋기와 글자 색이 체크와 같은 곡선으로 바뀐다.
        .dsAnimation(DSMotion.press, value: isDone)
    }

    @ViewBuilder
    private func check(_ parts: Parts) -> some View {
        let mark = DSCheckMark(isOn: isDone)
            // 체크하면 동그라미가 체크로 바뀌며 튄다(SF Symbols 효과).
            .symbolEffect(.bounce, value: isDone)
            .onGeometryChange(for: CGFloat.self) {
                min($0.size.width, $0.size.height)
            } action: {
                markSide = $0
            }
            .contentShape(Rectangle().inset(by: -DSCheckMark.tapOutset(markSide: markSide)))
        if let onToggle {
            Button(action: onToggle) { mark }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: isDone) { _, new in new }
                .accessibilityLabel(parts.toggleLabel)
        } else {
            mark
        }
    }

    @ViewBuilder
    private func content(_ parts: Parts) -> some View {
        let label = VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(title)
                .dsTextStyle(.itemTitle)
                .strikethrough(parts.isStruck)
                .foregroundStyle(parts.titleColor.color)
                .multilineTextAlignment(.leading)
            if let source {
                Group {
                    if source.isSentence {
                        Text(source.text).sentenceStyle(.footnote)
                    } else {
                        Text(source.text).dsTextStyle(.note)
                    }
                }
                .foregroundStyle(DSColor.inkSecondary)
                .lineLimit(1)
            }
            if leadingMeta != nil || trailingMeta != nil {
                // 가장 큰 글자에서 한 줄에 들어가지 않으면 위아래로 놓는다.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(leadingMeta ?? "")
                        Spacer()
                        Text(trailingMeta ?? "")
                    }
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        if let leadingMeta { Text(leadingMeta) }
                        if let trailingMeta { Text(trailingMeta) }
                    }
                }
                .dsTextStyle(.meta)
                .foregroundStyle(parts.metaColor.color)
            }
        }
        .frame(maxWidth: .infinity, minHeight: DSSpacing.tapMin, alignment: .leading)
        .contentShape(.rect)
        if let onOpen {
            // 면 전체가 눌리는 줄이라 문장 줄과 같은 누름 반응을 쓴다.
            Button(action: onOpen) { label }
                .dsPressable()
        } else {
            label
        }
    }
}
