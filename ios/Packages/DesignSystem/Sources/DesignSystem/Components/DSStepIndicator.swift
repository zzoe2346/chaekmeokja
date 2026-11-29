import SwiftUI

/// 여러 단계 중 어디인지 보이는 점. 지금 단계는 길쭉한 막대, 지난 단계는 채운 점, 남은 단계는 옅은 점.
/// 가이드, 묻는 시트, 되짚어 보기가 같이 쓴다. VoiceOver는 "2 / 3"처럼 읽는다.
public struct DSStepIndicator: View {
    public enum Dot: Equatable, Sendable {
        case done
        case current
        case upcoming
    }

    let current: Int
    let total: Int
    let accessibilityText: String?

    /// `current`는 0부터. `accessibilityText`가 `nil`이면 "n / m"을 읽는다.
    public init(current: Int, total: Int, accessibilityText: String? = nil) {
        self.current = current
        self.total = total
        self.accessibilityText = accessibilityText
    }

    /// 점마다 상태.
    public var dots: [Dot] {
        (0..<max(total, 0)).map { index in
            index < current ? .done : index == current ? .current : .upcoming
        }
    }

    /// VoiceOver가 읽는 글.
    public var spokenText: String {
        accessibilityText ?? "\(current + 1) / \(total)"
    }

    /// 점 지름.
    public static var dotSize: CGFloat { 7 }
    /// 지금 단계 막대 길이.
    public static var currentWidth: CGFloat { 18 }

    public var body: some View {
        HStack(spacing: DSSpacing.s1) {
            ForEach(Array(dots.enumerated()), id: \.offset) { _, dot in
                Capsule()
                    .fill(color(dot).color)
                    .frame(width: dot == .current ? Self.currentWidth : Self.dotSize, height: Self.dotSize)
            }
        }
        // 점은 누름과 같은 빠른 곡선. 동작 줄이기면 흐려짐만.
        .dsAnimation(DSMotion.press, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    private func color(_ dot: Dot) -> DSColorToken {
        switch dot {
        case .done, .current: .brand
        case .upcoming: .controlOff
        }
    }
}
