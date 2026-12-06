import SwiftUI

/// 원형 체크. 고른 것은 `brand` 체크, 안 고른 것은 `control-off` 테두리.
/// 고르기·해본 것 표시가 모두 이 모양을 쓴다. 상태는 색이 아니라 모양(채운 체크와 빈 원)으로도 구분된다.
///
/// 빈 원은 늘 그리고, 채운 체크는 그 위에서 크기와 투명도만 바꾼다. 기호를 바꿔 끼우면 줄이 움직이는 동안
/// 새 기호가 움직이는 부모를 따라가지 않아 옛 자리에 잔상이 남는다.
public struct DSCheckMark: View {
    let isOn: Bool
    let font: Font?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let onSymbol = "checkmark.circle.fill"
    private static let offSymbol = "circle"

    /// `font`가 `nil`이면 둘레 글자 크기를 따른다(`Label` 아이콘 자리).
    public init(isOn: Bool, font: Font? = .title3) {
        self.isOn = isOn
        self.font = font
    }

    public var symbol: String { isOn ? Self.onSymbol : Self.offSymbol }

    /// 원과 옆 글자 사이. 해보기 체크 원은 어디서나 카드(면) 끝 → 원 16pt(카드 안쪽 여백),
    /// 원 → 글자 이 값이다.
    public static let textGap: CGFloat = DSSpacing.s3

    /// 보이는 원(가로세로 중 짧은 변 `markSide`)을 누르는 칸이 `DSSpacing.tapMin` 이상이 되도록
    /// 원 둘레 사방에 더할 여백. 원은 작게 보여도 누르는 칸은 넓힌다. 원이 이미 크면 0.
    public static func tapOutset(markSide: CGFloat) -> CGFloat {
        max(0, (DSSpacing.tapMin - markSide) / 2)
    }

    public var color: DSColorToken { isOn ? .brand : .controlOff }

    /// 채운 체크의 크기. 안 고르면 작게 줄여 숨긴다. 동작 줄이기에서는 크기를 바꾸지 않는다.
    public static func scale(isOn: Bool, reduceMotion: Bool) -> CGFloat {
        isOn || reduceMotion ? 1 : 0.3
    }

    /// 채운 체크의 투명도.
    public static func opacity(isOn: Bool) -> Double {
        isOn ? 1 : 0
    }

    public var body: some View {
        ZStack {
            Image(systemName: Self.offSymbol)
                .foregroundStyle(DSColorToken.controlOff.color)
            Image(systemName: Self.onSymbol)
                .foregroundStyle(DSColorToken.brand.color)
                .scaleEffect(Self.scale(isOn: isOn, reduceMotion: reduceMotion))
                .opacity(Self.opacity(isOn: isOn))
        }
        .font(font)
        .accessibilityHidden(true)
    }
}
