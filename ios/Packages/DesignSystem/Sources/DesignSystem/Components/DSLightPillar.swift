import SwiftUI

/// 아래에서 위로 끌어올려 단계를 고르는 세로 빛 기둥(SEO-274). 손가락 높이가 곧 단계다.
/// 끄는 동안 채움이 손가락을 따라 오르내리고, 단계가 바뀔 때마다 햅틱이 한 번 울린다.
/// 손을 떼면 채움이 그 단계 높이로 맞춰지고, 고른 단계를 `selection`에 쓰고 `onRelease`로 놓기 전과 뒤 값을 알린다.
///
/// 울림 고르기에 쓴다. 단계 이름과 VoiceOver 문구는 `DSLevelSlider`와 같은 `Level`·`Copy`로 앱이 넘긴다.
/// 채움은 `brand`이고, 마지막 단계(인생문장)에서만 금색(`lifeGold`·`lifeGoldLine`)이다.
public struct DSLightPillar: View {
    /// 기둥 높이 기본값.
    public static let defaultHeight: CGFloat = 330
    /// 맨 아래를 짚어도 보이는 최소 채움. 맨 아래도 1단계다.
    public static let lowestProgress: Double = 0.06

    /// 놓을 때(또는 VoiceOver로 조절할 때) 알리는 값.
    public struct Release: Equatable, Sendable {
        /// 끌기 전 고른 단계. nil이면 안 고름.
        public let before: Int?
        /// 고른 단계(1부터).
        public let after: Int

        public init(before: Int?, after: Int) {
            self.before = before
            self.after = after
        }
    }

    /// 끄는 동안 상태. 뷰가 갖고 그린다. 햅틱은 `hapticCount`가 바뀔 때 울린다.
    public struct Tracking: Equatable, Sendable {
        let count: Int
        /// 확정된 단계. 바인딩에 쓰는 값이다. 끄는 동안은 끌기 전 값 그대로다.
        public private(set) var selection: Int?
        /// 지금 보이는 단계. 끄는 동안은 손가락 아래 단계. 안 골랐으면 nil.
        public private(set) var level: Int?
        /// 채움 높이 비율(0...1). 끄는 동안은 손가락 높이, 놓은 뒤에는 단계 높이.
        public private(set) var progress: Double
        public private(set) var isDragging = false
        /// 보이는 단계가 바뀐 횟수.
        public private(set) var hapticCount = 0

        public init(selection: Int?, count: Int) {
            self.count = max(count, 0)
            let valid = selection.flatMap { (1...max(count, 1)).contains($0) && count > 0 ? $0 : nil }
            self.selection = valid
            self.level = valid
            self.progress = Self.snapped(valid, count: count)
        }

        /// 손가락 y(기둥 위가 0)로 끈다.
        public mutating func drag(toY y: CGFloat, height: CGFloat) {
            guard count > 0 else { return }
            isDragging = true
            progress = DSLightPillar.progress(atY: y, height: height)
            show(DSLightPillar.level(forProgress: progress, count: count))
        }

        /// 손을 뗀다. 끌지 않았으면 nil.
        public mutating func release() -> Release? {
            guard isDragging, let level else { return nil }
            isDragging = false
            let before = selection
            selection = level
            progress = Self.snapped(level, count: count)
            return Release(before: before, after: level)
        }

        /// VoiceOver 조절. 1씩 바꾸고 양 끝에서 멈춘다. 바뀌지 않으면 nil.
        public mutating func adjust(by step: Int) -> Release? {
            guard count > 0, !isDragging else { return nil }
            let next = min(max((selection ?? 0) + step, 1), count)
            guard next != selection else { return nil }
            let before = selection
            selection = next
            show(next)
            progress = Self.snapped(next, count: count)
            return Release(before: before, after: next)
        }

        /// 바깥에서 바인딩 값을 바꿨을 때 맞춘다. 햅틱은 울리지 않는다(`hapticCount`를 이어받는다).
        mutating func sync(selection: Int?) {
            guard !isDragging else { return }
            let haptics = hapticCount
            self = Tracking(selection: selection, count: count)
            hapticCount = haptics
        }

        private mutating func show(_ next: Int) {
            guard next != level else { return }
            level = next
            hapticCount += 1
        }

        private static func snapped(_ level: Int?, count: Int) -> Double {
            guard let level, count > 0 else { return 0 }
            return Double(level) / Double(count)
        }
    }

    /// 단계가 바뀔 때 한 번 울리는 진동(SEO-284). 낮은 단계는 약하게, 높을수록 세게. 시제품(`ProtoHaptics.level`) 값이다.
    public struct Haptic: Equatable, Sendable {
        /// 진동 무게. 순서대로 세다.
        public enum Weight: Int, Comparable, Sendable {
            case light, medium, heavy

            public static func < (lhs: Weight, rhs: Weight) -> Bool { lhs.rawValue < rhs.rawValue }
        }

        public let weight: Weight
        /// 세기(0...1).
        public let intensity: Double

        public init(weight: Weight, intensity: Double) {
            self.weight = weight
            self.intensity = intensity
        }

        var feedback: SensoryFeedback {
            switch weight {
            case .light: .impact(weight: .light, intensity: intensity)
            case .medium: .impact(weight: .medium, intensity: intensity)
            case .heavy: .impact(weight: .heavy, intensity: intensity)
            }
        }
    }

    /// 단계 진동의 가장 약한 세기와, 단계 하나(5단계 기준)마다 더하는 세기.
    private static let hapticBase: Double = 0.45
    private static let hapticStep: Double = 0.11

    /// `level`단계(1부터)의 진동. 단계 5개 기준으로 1은 가볍게, 2·3은 보통, 4·5는 묵직하게. 세기는 단계마다 커진다.
    /// 단계 수가 다르면 같은 비율로 맞춘다.
    public static func haptic(forLevel level: Int, count: Int) -> Haptic {
        let scaled = count > 0 ? Double(level) * 5 / Double(count) : Double(level)
        let weight: Haptic.Weight = scaled >= 4 ? .heavy : (scaled >= 2 ? .medium : .light)
        return Haptic(weight: weight, intensity: min(1, hapticBase + scaled * hapticStep))
    }

    /// 손가락 y(기둥 위가 0)의 채움 비율. `lowestProgress...1`로 묶는다.
    public static func progress(atY y: CGFloat, height: CGFloat) -> Double {
        guard height > 0 else { return 1 }
        return min(1, max(lowestProgress, 1 - Double(y / height)))
    }

    /// 채움 비율의 단계(1...count). 단계마다 같은 높이를 나눠 갖는다.
    public static func level(forProgress progress: Double, count: Int) -> Int {
        guard count > 0 else { return 1 }
        // 0.6 × 5가 3.0000000000000004가 되어 한 단계 올라가지 않게 아주 조금 뺀다.
        let raw = Int((progress * Double(count) - 1e-9).rounded(.up))
        return min(max(raw, 1), count)
    }

    /// VoiceOver 값. 고른 단계의 이름, 안 골랐으면 `copy.unselected`.
    public static func accessibilityValue(
        level: Int?, levels: [DSLevelSlider.Level], copy: DSLevelSlider.Copy
    ) -> String {
        guard let level, levels.indices.contains(level - 1) else { return copy.unselected }
        return levels[level - 1].name
    }

    private static let width: CGFloat = 92
    private static let handleInset: CGFloat = 20
    private static let handleHeight: CGFloat = 30
    /// 손잡이가 채움 끝보다 들어가 앉는 깊이.
    private static let handleSink: CGFloat = 34
    /// 채움이 없을 때 손잡이가 바닥에서 뜨는 높이.
    private static let handleFloor: CGFloat = 6
    /// 손잡이 그림자.
    private static let handleShadowOpacity: Double = 0.35
    private static let handleShadowRadius: CGFloat = 8
    private static let handleShadowY: CGFloat = 3
    /// 기둥 면의 짙기. 아래 바탕(흐르는 빛)이 조금 비친다.
    private static let trackOpacity: Double = 0.9
    /// 끄는 동안 채움 끝 빛 번짐.
    private static let draggingGlowRadius: CGFloat = 22
    private static let nudgeDistance: CGFloat = 10
    private static let draggingHandleScale: CGFloat = 1.12
    private static let tickWidth: CGFloat = 26
    private static let tickHeight: CGFloat = 3
    private static let fillBaseOpacity: Double = 0.55
    private static let glowOpacity: Double = 0.6
    private static let tickOnFillOpacity: Double = 0.5

    let levels: [DSLevelSlider.Level]
    @Binding var selection: Int?
    let copy: DSLevelSlider.Copy
    let height: CGFloat
    let onRelease: @MainActor (Release) -> Void
    let onTrack: @MainActor (Tracking) -> Void

    @State private var tracking: Tracking

    /// - Parameters:
    ///   - selection: 고른 단계(1부터). nil이면 안 고름. 놓을 때 고른 단계를 쓴다.
    ///   - height: 기둥 높이.
    ///   - onRelease: 놓을 때(VoiceOver 조절 때도) 한 번. 놓기 전과 뒤 값.
    ///   - onTrack: 끄는 동안 손가락 아래 단계나 채움이 바뀔 때마다, 그리고 놓을 때. 화면이 손가락을 따라 바뀌게 한다(SEO-284).
    public init(
        levels: [DSLevelSlider.Level],
        selection: Binding<Int?>,
        copy: DSLevelSlider.Copy,
        height: CGFloat = DSLightPillar.defaultHeight,
        onRelease: @escaping @MainActor (DSLightPillar.Release) -> Void = { _ in },
        onTrack: @escaping @MainActor (DSLightPillar.Tracking) -> Void = { _ in }
    ) {
        self.levels = levels
        self._selection = selection
        self.copy = copy
        self.height = height
        self.onRelease = onRelease
        self.onTrack = onTrack
        self._tracking = State(initialValue: Tracking(selection: selection.wrappedValue, count: levels.count))
    }

    private var isLast: Bool { tracking.level != nil && tracking.level == levels.count }

    /// 채움 위 끝 색.
    private var fillTop: Color { isLast ? DSColor.lifeGoldLine : DSColor.brand }
    /// 채움 아래 끝 색.
    private var fillBottom: Color { isLast ? DSColor.lifeGold : DSColor.brand.opacity(Self.fillBaseOpacity) }

    public var body: some View {
        let fill = tracking.progress * height
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: DSRadius.xl)
                .fill(DSColor.surface.opacity(Self.trackOpacity))
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.xl).strokeBorder(
                        DSColor.separator, lineWidth: DSStroke.regular))

            RoundedRectangle(cornerRadius: DSRadius.xl)
                .fill(LinearGradient(colors: [fillBottom, fillTop], startPoint: .bottom, endPoint: .top))
                .frame(height: fill)
                .shadow(
                    color: fillTop.opacity(tracking.level == nil ? 0 : Self.glowOpacity),
                    radius: tracking.isDragging ? Self.draggingGlowRadius : DSSpacing.s3)

            ticks
            handle(fill: fill)
        }
        .frame(width: Self.width, height: height)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in tracking.drag(toY: value.location.y, height: height) }
                .onEnded { _ in
                    let release = DSMotion.perform(DSMotion.settle) { tracking.release() }
                    commit(release)
                }
        )
        .sensoryFeedback(trigger: tracking.hapticCount) { _, _ in
            tracking.level.map { Self.haptic(forLevel: $0, count: levels.count).feedback }
        }
        .onChange(of: tracking) { _, new in onTrack(new) }
        .accessibilityElement()
        .accessibilityLabel(copy.accessibilityLabel)
        .accessibilityValue(Self.accessibilityValue(level: tracking.level, levels: levels, copy: copy))
        .accessibilityAdjustableAction { direction in
            let step: Int
            switch direction {
            case .increment: step = 1
            case .decrement: step = -1
            @unknown default: return
            }
            let release = DSMotion.perform { tracking.adjust(by: step) }
            commit(release)
        }
        .onChange(of: selection) { _, new in
            guard new != tracking.selection else { return }
            DSMotion.perform { tracking.sync(selection: new) }
        }
    }

    /// 단계 사이 눈금. 채움 아래 눈금은 채움 위에서 보이게 옅은 흰색.
    private var ticks: some View {
        VStack(spacing: 0) {
            ForEach(Array((1..<max(levels.count, 1)).reversed()), id: \.self) { step in
                Spacer(minLength: 0)
                Capsule()
                    .fill(
                        step < (tracking.level ?? 0)
                            ? DSColor.onBrand.opacity(Self.tickOnFillOpacity) : DSColor.separator
                    )
                    .frame(width: Self.tickWidth, height: Self.tickHeight)
            }
            Spacer(minLength: 0)
        }
        .frame(height: height)
        .allowsHitTesting(false)
    }

    /// 채움 끝의 손잡이. 고르기 전에는 위로 살짝 들썩이며 끌어올리라고 알린다.
    private func handle(fill: CGFloat) -> some View {
        Capsule()
            .fill(DSColor.ink)
            .frame(width: Self.width - Self.handleInset, height: Self.handleHeight)
            .overlay {
                Image(systemName: "chevron.up")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(DSColor.surface)
            }
            .shadow(
                color: DSColor.night.opacity(Self.handleShadowOpacity), radius: Self.handleShadowRadius,
                y: Self.handleShadowY
            )
            .scaleEffect(tracking.isDragging ? Self.draggingHandleScale : 1)
            .dsAnimation(DSMotion.grab, value: tracking.isDragging)
            .offset(y: -max(Self.handleFloor, fill - Self.handleSink))
            .dsNudge(isActive: tracking.level == nil && !tracking.isDragging, distance: Self.nudgeDistance)
            .accessibilityHidden(true)
    }

    private func commit(_ release: Release?) {
        guard let release else { return }
        selection = release.after
        onRelease(release)
    }
}
