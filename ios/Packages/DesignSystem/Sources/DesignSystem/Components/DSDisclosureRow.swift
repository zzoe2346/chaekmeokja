import SwiftUI

/// 줄 끝 꺾쇠. 다른 화면으로 가는 줄(`chevron.right`)과 접고 펴는 줄(`chevron.down`·`chevron.up`)이 같은 크기와 색을 쓴다.
/// 시스템 `NavigationLink` 꺾쇠와 같은 모양이다.
public struct DSChevron: View {
    public enum Direction: Equatable, Sendable {
        case forward
        case collapsed
        case expanded

        public var symbol: String {
            switch self {
            case .forward: "chevron.right"
            case .collapsed: "chevron.down"
            case .expanded: "chevron.up"
            }
        }
    }

    let direction: Direction
    let color: DSColorToken

    /// 색은 기본 `ink-tertiary`. 강조색 줄(오늘의 문장 카드 아래 줄)에서는 `brand`를 넘긴다.
    public init(_ direction: Direction = .forward, color: DSColorToken = .inkTertiary) {
        self.direction = direction
        self.color = color
    }

    public var body: some View {
        Image(systemName: direction.symbol)
            .dsTextStyle(.sectionTitle)
            .foregroundStyle(color.color)
            .accessibilityHidden(true)
    }
}

/// 다른 화면으로 가는 줄 모양. 왼쪽 내용, 오른쪽 끝에 꺾쇠. 시트를 여는 버튼 줄이 옆 `NavigationLink` 줄과 같아 보이게 한다.
public struct DSNavRow<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        HStack {
            content
            Spacer(minLength: DSSpacing.s2)
            DSChevron(.forward)
        }
        .frame(minHeight: DSSpacing.tapMin)
        .contentShape(.rect)
    }
}

/// 접고 펴는 줄. 왼쪽 이름, 오른쪽 개수와 꺾쇠(접힘 아래, 펼침 위). 다 읽은 책, 해본 것, 책 고르기가 같이 쓴다.
public struct DSDisclosureRow: View {
    /// 펼침·접힘을 읽어 주는 문구. 앱은 카탈로그 키로 넘긴다. `nil`이면 상태를 읽지 않는다.
    public struct Copy: Equatable, Sendable {
        public let expanded: String
        public let collapsed: String

        public init(expanded: String, collapsed: String) {
            self.expanded = expanded
            self.collapsed = collapsed
        }
    }

    let title: String
    let count: String?
    let isExpanded: Bool
    let copy: Copy?
    let accessibilityLabel: String?
    let action: @MainActor () -> Void

    public init(
        _ title: String, count: String? = nil, isExpanded: Bool, copy: Copy? = nil, accessibilityLabel: String? = nil,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.count = count
        self.isExpanded = isExpanded
        self.copy = copy
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    public var direction: DSChevron.Direction { isExpanded ? .expanded : .collapsed }

    /// VoiceOver가 읽는 펼침, 접힘 상태. 문구가 없으면 빈 글.
    public var accessibilityValueText: String {
        copy.map { isExpanded ? $0.expanded : $0.collapsed } ?? ""
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.s2) {
                Text(title)
                    .foregroundStyle(DSColor.ink)
                Spacer(minLength: DSSpacing.s2)
                if let count {
                    Text(count)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.inkSecondary)
                }
                DSChevron(direction)
            }
            .frame(minHeight: DSSpacing.tapMin)
            .contentShape(.rect)
        }
        .accessibilityLabel(accessibilityLabel ?? title)
        .accessibilityValue(accessibilityValueText)
    }
}
