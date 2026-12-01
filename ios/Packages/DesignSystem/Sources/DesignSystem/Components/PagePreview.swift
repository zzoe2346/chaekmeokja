import SwiftUI

/// 찍은 페이지를 가로 꽉 차게 크게 보이는 미리보기. 누르면 원본 보기로 간다.
/// 못 읽은 사진은 `.blurred`로 흐리게 보여 왜 못 읽었는지 바로 보이게 한다.
/// 사진은 쓰는 쪽이 그린다. 받기 전에는 `surface-sunken` 자리.
public struct PagePreview<Content: View>: View {
    public enum Style: Equatable, Sendable {
        case plain
        /// 못 읽음. 사진을 흐리게.
        case blurred
    }

    /// 뷰가 그리는 값. 테스트는 뷰를 탐색하지 않고 이 값을 본다.
    public struct Parts {
        public let cornerRadius: CGFloat
        public let blurRadius: CGFloat
        public let tap: DSPartAction
    }

    /// 미리보기 높이. 화면 크기 상수다.
    static var height: CGFloat { 280 }
    /// `.blurred`의 흐림 정도.
    static var blurAmount: CGFloat { 3 }

    let style: Style
    let accessibilityLabel: String
    let onTap: @MainActor () -> Void
    let content: Content

    public init(
        style: Style = .plain, accessibilityLabel: String, onTap: @escaping @MainActor () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.style = style
        self.accessibilityLabel = accessibilityLabel
        self.onTap = onTap
        self.content = content()
    }

    public var parts: Parts {
        Parts(
            cornerRadius: DSRadius.md,
            blurRadius: style == .blurred ? Self.blurAmount : 0,
            tap: DSPartAction(title: accessibilityLabel, perform: onTap)
        )
    }

    public var body: some View {
        let parts = parts
        Button(action: parts.tap.perform) {
            RoundedRectangle(cornerRadius: parts.cornerRadius)
                .fill(DSColor.surfaceSunken)
                .overlay {
                    content
                        .blur(radius: parts.blurRadius)
                }
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
                .clipShape(.rect(cornerRadius: parts.cornerRadius))
                .shadow(color: DSColor.separator, radius: DSStroke.regular * 2, y: DSStroke.hairline)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.tap.title)
        .accessibilityAddTraits(.isButton)
    }
}
