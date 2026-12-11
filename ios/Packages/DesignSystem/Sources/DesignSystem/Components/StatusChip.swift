import SwiftUI

/// 상태를 짧게 알리는 캡슐 칩. 서재 "이어서 하기"와 책 상세 머리가 쓴다.
public struct StatusChip: View {
    /// 칩 색 갈래.
    public enum Tone: Equatable, Sendable {
        /// 기본. `brand-tint` 면, `brand` 글자(읽는 중, 사진 N장 보기).
        case brand
        /// 끝난 것. `surface-sunken` 면, `ink-secondary` 글자(다 읽음).
        case muted
        /// 주의. `warning-tint` 면, `warning` 글자(마치기만 남음).
        case warn
        /// 책 색 면(`BookTintHeader`) 위. `on-book-fill` 면, `on-book` 글자.
        case onBook
    }

    public struct Parts: Equatable {
        public let text: String
        public let foreground: DSColorToken
        public let background: DSColorToken
        public let horizontalPadding: CGFloat
        public let verticalPadding: CGFloat
        /// 눌러서 바꿀 수 있는 칩이면 글자 뒤에 ⌄.
        public let showsChevron: Bool
    }

    let text: String
    public private(set) var tone: Tone
    private var showsChevron = false

    public init(_ text: String, tone: Tone = .brand) {
        self.text = text
        self.tone = tone
    }

    /// 눌러서 바꿀 수 있다는 표시(⌄)를 단 칩. 메뉴의 라벨로 쓴다.
    public func withChevron() -> StatusChip {
        var chip = self
        chip.showsChevron = true
        return chip
    }

    /// 같은 글자를 다른 색 갈래로.
    public func tone(_ tone: Tone) -> StatusChip {
        var chip = self
        chip.tone = tone
        return chip
    }

    public var parts: Parts {
        let colors: (foreground: DSColorToken, background: DSColorToken) =
            switch tone {
            case .brand: (.brand, .brandTint)
            case .muted: (.inkSecondary, .surfaceSunken)
            case .warn: (.warning, .warningTint)
            case .onBook: (.onBook, .onBookFill)
            }
        return Parts(
            text: text,
            foreground: colors.foreground,
            background: colors.background,
            horizontalPadding: DSSpacing.s2,
            verticalPadding: DSSpacing.s1,
            showsChevron: showsChevron
        )
    }

    public var body: some View {
        let parts = parts
        HStack(spacing: DSSpacing.s1) {
            Text(parts.text)
            if parts.showsChevron {
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(parts.foreground.color)
        .padding(.horizontal, parts.horizontalPadding)
        .padding(.vertical, parts.verticalPadding)
        .background(parts.background.color, in: .capsule)
    }
}
