import SwiftUI

/// 단계를 하나 고르는 막대. 위에 고른 단계의 이름과 뜻, 아래에 단계 수만큼 눈금이 있는 막대.
/// 막대를 누르거나 끌어서 고른다. 끄는 동안은 지나는 단계를 보이기만 하고, 손을 뗄 때 한 번 `onSelect`를 부른다.
/// 안 골랐으면 손잡이 없이 `Copy.unselected`만 보인다. 고른 뒤에는 안 고름으로 돌아가지 않는다.
///
/// 울림(문장 상세의 내 감상, 독서 뒤 감상 시트)이 같은 부품을 쓴다. 단계 이름과 뜻은 앱이 카탈로그에서 넘긴다.
/// 채움 색은 단계가 오를수록 옅은 `brand`에서 짙은 `brand`로 가고, 마지막 단계는 `brand` 그대로다.
public struct DSLevelSlider: View {
    /// 단계 하나의 이름과 뜻.
    public struct Level: Equatable, Sendable {
        public let name: String
        public let meaning: String

        public init(name: String, meaning: String) {
            self.name = name
            self.meaning = meaning
        }
    }

    /// 화면 문구. 앱이 카탈로그 키로 넘긴다.
    public struct Copy: Equatable, Sendable {
        /// 안 골랐을 때 이름 자리 글.
        public let unselected: String
        /// VoiceOver 이름(예: 울림).
        public let accessibilityLabel: String

        public init(unselected: String, accessibilityLabel: String) {
            self.unselected = unselected
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        public let title: String
        /// 고른 단계의 뜻. 안 골랐으면 nil.
        public let meaning: String?
        public let tickCount: Int
        /// 채운 눈금 수. 고른 단계까지.
        public let filledTickCount: Int
        public let showsThumb: Bool
    }

    let levels: [Level]
    let selection: Int?
    let copy: Copy
    let onSelect: @MainActor (Int) -> Void

    /// 끄는 동안 손가락 아래 단계. 손을 떼면 비운다.
    @State private var draggingLevel: Int?

    /// 1단계 채움의 `brand` 불투명도. 마지막 단계는 1이다. 1단계도 빈 눈금과 구분되게 너무 옅게 두지 않는다.
    private static let lowestTintOpacity: Double = 0.4
    private static let thumbSize: CGFloat = 26
    private static let trackHeight: CGFloat = 4
    private static let tickSize: CGFloat = 8
    private static let emptyTrackOpacity: Double = 0.5

    /// - Parameters:
    ///   - selection: 고른 단계(1부터). nil이면 안 고름.
    ///   - onSelect: 단계를 고를 때(1부터). 끌 때는 손을 뗄 때 한 번. 지금 단계와 같으면 부르지 않는다.
    public init(levels: [Level], selection: Int?, copy: Copy, onSelect: @escaping @MainActor (Int) -> Void) {
        self.levels = levels
        self.selection = selection
        self.copy = copy
        self.onSelect = onSelect
    }

    /// 고른 단계. 범위 밖이면 nil(안 고름).
    private var selected: Int? {
        guard let selection, (1...max(levels.count, 1)).contains(selection), !levels.isEmpty else { return nil }
        return selection
    }

    /// 그리는 단계. 끄는 동안은 손가락 아래 단계.
    private var shown: Int? { draggingLevel ?? selected }

    public var parts: Parts { parts(for: selected) }

    private func parts(for level: Int?) -> Parts {
        guard let level else {
            return Parts(
                title: copy.unselected, meaning: nil, tickCount: levels.count, filledTickCount: 0, showsThumb: false)
        }
        let item = levels[level - 1]
        return Parts(
            title: item.name, meaning: item.meaning, tickCount: levels.count, filledTickCount: level,
            showsThumb: true)
    }

    /// 막대 위 x(0...width)에서 가장 가까운 단계(1...count). 막대 밖은 양 끝 단계.
    public static func level(at x: CGFloat, width: CGFloat, count: Int) -> Int {
        guard count > 1, width > 0 else { return 1 }
        let step = width / CGFloat(count - 1)
        let level = Int((x / step).rounded()) + 1
        return min(max(level, 1), count)
    }

    private var tint: Color {
        guard let shown else { return DSColor.controlOff }
        guard levels.count > 1, shown < levels.count else { return DSColor.brand }
        let ratio = Double(shown - 1) / Double(levels.count - 1)
        return DSColor.brand.opacity(Self.lowestTintOpacity + (1 - Self.lowestTintOpacity) * ratio)
    }

    public var body: some View {
        // 끄는 동안은 손가락 아래 단계의 이름과 뜻을 보인다.
        let parts = parts(for: shown)
        VStack(spacing: DSSpacing.s3) {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(parts.title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(shown == nil ? DSColor.inkSecondary : tint)
                // 안 골랐을 때도 자리를 잡아 두어, 고르는 순간 아래가 밀리지 않게 한다.
                Text(parts.meaning ?? levels.first?.meaning ?? "")
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkSecondary)
                    .opacity(parts.meaning == nil ? 0 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.numericText())
            .dsAnimation(value: shown)
            .accessibilityHidden(true)

            track
            if let first = levels.first, let last = levels.last {
                HStack {
                    Text(first.name)
                    Spacer()
                    Text(last.name)
                }
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
                .accessibilityHidden(true)
            }
        }
        .sensoryFeedback(.selection, trigger: shown)
        // 마지막 단계에 닿을 때만 성공 햅틱을 더한다.
        .sensoryFeedback(.success, trigger: shown) { old, new in
            new == levels.count && old != levels.count
        }
    }

    private var track: some View {
        GeometryReader { proxy in
            let inset = Self.thumbSize / 2
            let width = max(proxy.size.width - inset * 2, 0)
            let count = levels.count
            let step = count > 1 ? width / CGFloat(count - 1) : 0
            let x = { (level: Int) in inset + step * CGFloat(level - 1) }
            ZStack(alignment: .leading) {
                Capsule().fill(DSColor.controlOff.opacity(Self.emptyTrackOpacity))
                    .frame(width: width, height: Self.trackHeight)
                    .offset(x: inset)
                if let shown {
                    Capsule().fill(tint)
                        .frame(width: step * CGFloat(shown - 1), height: Self.trackHeight)
                        .offset(x: inset)
                }
                ForEach(Array(levels.indices), id: \.self) { index in
                    Circle()
                        .fill(index < (shown ?? 0) ? tint : DSColor.controlOff)
                        .frame(width: Self.tickSize, height: Self.tickSize)
                        .position(x: x(index + 1), y: proxy.size.height / 2)
                }
                if let shown {
                    Circle()
                        .fill(DSColor.bg)
                        .overlay(Circle().strokeBorder(tint, lineWidth: DSStroke.regular))
                        .shadow(color: DSColor.separator, radius: DSStroke.regular * 2, y: DSStroke.hairline)
                        .frame(width: Self.thumbSize, height: Self.thumbSize)
                        .position(x: x(shown), y: proxy.size.height / 2)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard count > 0 else { return }
                        draggingLevel = Self.level(at: value.location.x - inset, width: width, count: count)
                    }
                    .onEnded { value in
                        draggingLevel = nil
                        guard count > 0 else { return }
                        select(Self.level(at: value.location.x - inset, width: width, count: count))
                    }
            )
            .dsAnimation(value: shown)
        }
        .frame(height: DSSpacing.tapMin)
        .accessibilityElement()
        .accessibilityLabel(copy.accessibilityLabel)
        .accessibilityValue(accessibilityValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(min((selected ?? 0) + 1, levels.count))
            case .decrement: select(max((selected ?? 2) - 1, 1))
            @unknown default: break
            }
        }
    }

    private var accessibilityValue: String {
        guard let selected else { return copy.unselected }
        let level = levels[selected - 1]
        return "\(level.name), \(level.meaning)"
    }

    private func select(_ level: Int) {
        guard !levels.isEmpty, level != selection else { return }
        onSelect(level)
    }
}
