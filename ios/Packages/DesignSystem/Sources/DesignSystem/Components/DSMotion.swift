import SwiftUI
import UIKit

// 움직임의 단일 출처. 앱의 곡선, 전환, 동작 줄이기 처리는 이 파일의 토큰, 함수, 수식어로만 만든다(ADR 0039).
// 화면에서 `withAnimation`, `.animation(_:value:)`, 곡선 이름을 직접 쓰지 않는다.

/// 움직임 토큰. 화면은 숫자 대신 이것만 쓴다.
/// 모두 스프링이라 움직이는 중에 다시 눌러도 끊기지 않고 이어진다.
public enum DSMotion {
    /// 손에 바로 붙는 반응. 누름, 체크, 칩 고르기, 단계 점. 튕김 없이 빠르게.
    public static var press: Animation { .spring(duration: 0.22, bounce: 0) }
    /// 화면 안 상태 바뀜. 단계, 펼치기, 줄 넣고 빼기, 띠, 빈 상태, 숫자. 끝에서 아주 살짝 튕긴다.
    public static var standard: Animation { .spring(duration: 0.5, bounce: 0.15) }
    /// 큰 덩어리가 옆으로 바뀜. 시트 안 장 넘김, 되짚어 보기 사진 넘김. 조금 느리고 부드럽게.
    public static var gentle: Animation { .spring(duration: 0.6, bounce: 0.1) }
    /// 동작 줄이기에서 모든 움직임 대신 쓰는 흐려짐.
    public static var fade: Animation { .easeInOut(duration: 0.2) }

    /// 누르는 동안 크기.
    public static var pressedScale: CGFloat { 0.97 }
    /// 누르는 동안 불투명도. 크기가 바뀌지 않는 동작 줄이기에서도 눌린 것이 보이게 한다.
    public static var pressedOpacity: Double { 0.85 }

    /// 지금 기기에서 동작 줄이기가 켜졌는지. 뷰 밖(모델, 버튼 동작)에서 쓴다. 뷰 안에서는 환경 값을 쓴다.
    public static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled }

    /// 동작 줄이기를 따라 고른 곡선. 줄이기면 `fade`.
    public static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : animation
    }

    /// `perform`이 불릴 때마다 한 번 불린다. 화면 모델 테스트가 "한 번의 상태 바뀜에 움직임 한 번"을 세는 데 쓴다.
    /// 작업 지역 값이라 그 작업(과 그 안에서 만든 `Task`) 안의 움직임만 센다. 앱에서는 늘 nil이다.
    @TaskLocal public static var performObserver: (@Sendable () -> Void)?

    /// 상태를 바꾸는 쪽이 쓴다. `withAnimation` 대신 이것만 쓴다. 동작 줄이기면 흐려짐으로 바꾼다.
    @discardableResult
    public static func perform<Result>(
        _ animation: Animation = standard,
        _ body: () throws -> Result
    ) rethrows -> Result {
        performObserver?()
        return try withAnimation(resolved(animation, reduceMotion: isReduced), body)
    }
}

/// 나타나고 사라지는 덩어리에 붙이는 전환. 동작 줄이기면 모두 흐려짐만 남는다.
public enum DSTransition {
    /// 흐려지며 나타나고 사라짐. 문구, 카드 글자 바뀜, 사진 덮기, 휠.
    public static var fade: AnyTransition { .opacity }
    /// 아래에서 올라오고 내려감. 실행 취소 띠, 토스트, 촬영 확인 카드.
    public static var rise: AnyTransition {
        DSMotion.isReduced ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }
    /// 펼쳐지는 줄. 위에서 살짝 내려오며 나타남.
    public static var reveal: AnyTransition {
        DSMotion.isReduced ? .opacity : .push(from: .top).combined(with: .opacity)
    }
    /// 옆으로 넘김. `forward`면 오른쪽에서 들어옴. 시트 안 장, 되짚어 보기 사진.
    public static func page(forward: Bool) -> AnyTransition {
        DSMotion.isReduced ? .opacity : .push(from: forward ? .trailing : .leading)
    }
}

/// 누르는 동안 살짝 작아졌다가 떼면 스프링으로 돌아오는 버튼 모양. 카드, 목록 줄처럼 면 전체가 눌리는 곳에 쓴다.
/// 글자 버튼은 `dsText()`, 캡슐 버튼은 `dsPrimary()` 같은 시스템 모양을 그대로 쓴다.
public struct DSPressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .contentShape(.rect)
            .scaleEffect(isPressed && !reduceMotion ? DSMotion.pressedScale : 1)
            .opacity(isPressed ? DSMotion.pressedOpacity : 1)
            .animation(DSMotion.resolved(DSMotion.press, reduceMotion: reduceMotion), value: isPressed)
    }
}

extension View {
    /// 누름 반응(`DSPressableButtonStyle`). `Button`, `NavigationLink`에 붙인다.
    public func dsPressable() -> some View {
        buttonStyle(DSPressableButtonStyle())
    }

    /// `value`가 바뀌면 이 뷰 안의 변화를 움직인다. `.animation(_:value:)` 대신 이것만 쓴다. 동작 줄이기면 흐려짐.
    public func dsAnimation(_ animation: Animation = DSMotion.standard, value: some Equatable) -> some View {
        modifier(DSAnimationModifier(animation: animation, value: value))
    }

    /// 불러오는 중, 실패, 빈 상태, 내용 사이를 흐려지며 바꾼다.
    /// 화면은 `switch model.phase`로 그린 바깥에 `.dsPhaseTransition(model.phase)`를 붙인다.
    /// 같은 단계 안에서 빈 상태와 목록이 갈리면 둘째 값(`isEmpty`)을 같이 넘긴다.
    public func dsPhaseTransition(_ phase: some Equatable) -> some View {
        dsAnimation(DSMotion.standard, value: phase)
    }

    /// 단계와 함께 빈 상태 같은 둘째 값이 바뀔 때도 흐려지며 바꾼다.
    public func dsPhaseTransition(_ phase: some Equatable, _ detail: some Equatable) -> some View {
        dsAnimation(DSMotion.standard, value: phase).dsAnimation(DSMotion.standard, value: detail)
    }
}

private struct DSAnimationModifier<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(DSMotion.resolved(animation, reduceMotion: reduceMotion), value: value)
    }
}

// MARK: - 사진 → 전체 화면 확대

/// 사진 → 전체 화면 보기의 전환 모양. 확대 전환은 이 한 곳에만 쓴다(ADR 0039). 동작 줄이기면 흐려짐.
public enum DSZoomStyle: Equatable {
    /// 누른 사진 자리에서 커지고, 닫으면 그 자리로 줄어든다(시스템 확대 전환).
    case zoom
    /// 제자리에서 흐려지며 열고 닫는다(`DSTransition.fade`).
    case fade

    public static func resolved(reduceMotion: Bool) -> DSZoomStyle {
        reduceMotion ? .fade : .zoom
    }
}

extension View {
    /// 확대 전환의 출발 자리. 누르면 전체 화면으로 여는 사진에 붙인다. 같은 `id`와 이름 공간을 `dsZoomCover`에 넘긴다.
    /// `cornerRadius`는 그 사진의 모서리. 커지기 시작과 끝에서 모서리가 튀지 않게 한다.
    public func dsZoomSource(
        id: some Hashable, in namespace: Namespace.ID, cornerRadius: CGFloat = DSRadius.sm
    ) -> some View {
        matchedTransitionSource(id: AnyHashable(id), in: namespace) { source in
            source.clipShape(.rect(cornerRadius: cornerRadius))
        }
    }

    /// 확대 전환으로 띄우는 전체 화면(`fullScreenCover`). 닫으면 출발 자리로 줄어든다.
    /// 동작 줄이기면 확대 대신 제자리에서 흐려지며 열고 닫는다(`DSTransition.fade`).
    /// 사진 → 전체 화면 보기에만 쓴다. 화면 사이 이동과 시트는 시스템 기본이다.
    public func dsZoomCover<Content: View>(
        isPresented: Binding<Bool>,
        sourceID: some Hashable,
        in namespace: Namespace.ID,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(
            DSZoomCoverModifier(
                isPresented: isPresented, sourceID: AnyHashable(sourceID), namespace: namespace, cover: content))
    }
}

private struct DSZoomCoverModifier<Cover: View>: ViewModifier {
    @Binding var isPresented: Bool
    let sourceID: AnyHashable
    let namespace: Namespace.ID
    let cover: () -> Cover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 띄울 때 고른 모양. 띄운 동안 동작 줄이기를 바꿔도 닫을 때 같은 모양으로 닫는다.
    @State private var style: DSZoomStyle = .zoom
    /// 시스템 덮개가 떠 있는지. 흐려짐에서는 내용이 다 사라진 뒤에 내린다.
    @State private var isCoverPresented = false
    /// 흐려짐에서 덮개 안 내용이 보이는지.
    @State private var isFadeShown = false

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: coverBinding) {
                DSZoomCoverContent(
                    style: style, sourceID: sourceID, namespace: namespace, isFadeShown: $isFadeShown,
                    cover: cover)
            }
            .onChange(of: isPresented, initial: true) { _, presented in
                presented ? open() : close()
            }
    }

    /// 시스템이 닫으면(확대 전환의 끌어 닫기) 부른 쪽 값도 내린다.
    private var coverBinding: Binding<Bool> {
        Binding(
            get: { isCoverPresented },
            set: { presented in
                isCoverPresented = presented
                if !presented { isPresented = false }
            }
        )
    }

    private func open() {
        guard !isCoverPresented else { return }
        style = DSZoomStyle.resolved(reduceMotion: reduceMotion)
        switch style {
        case .zoom:
            isCoverPresented = true
        case .fade:
            // 덮개는 움직임 없이 띄우고, 안의 내용이 흐려지며 나타난다(`DSZoomCoverContent`).
            isFadeShown = false
            withoutAnimation { isCoverPresented = true }
        }
    }

    private func close() {
        guard isCoverPresented else { return }
        switch style {
        case .zoom:
            isCoverPresented = false
        case .fade:
            withAnimation(DSMotion.fade) {
                isFadeShown = false
            } completion: {
                // 흐려지는 동안 다시 열었으면 내리지 않고 다시 보인다.
                if isPresented {
                    withAnimation(DSMotion.fade) { isFadeShown = true }
                } else {
                    withoutAnimation { isCoverPresented = false }
                }
            }
        }
    }

    private func withoutAnimation(_ body: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, body)
    }
}

/// 덮개 안 내용. 확대면 시스템 확대 전환을 붙이고, 흐려짐이면 투명한 덮개 위에서 내용만 흐려지며 나타난다.
private struct DSZoomCoverContent<Cover: View>: View {
    let style: DSZoomStyle
    let sourceID: AnyHashable
    let namespace: Namespace.ID
    @Binding var isFadeShown: Bool
    let cover: () -> Cover

    var body: some View {
        switch style {
        case .zoom:
            cover()
                .navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        case .fade:
            ZStack {
                if isFadeShown {
                    cover()
                        .transition(DSTransition.fade)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .presentationBackground(.clear)
            .onAppear {
                withAnimation(DSMotion.fade) { isFadeShown = true }
            }
        }
    }
}

// MARK: - 결산

// 독서 끝 요약의 한 장 결산(SummaryView)이 쓰는 곡선과 진동.

extension DSMotion {
    /// 결산이 뜨면 막대가 자라고 인생문장 카드가 떠오름. 느리게 크게 튕긴다.
    public static var wrapGrow: Animation { .spring(duration: 0.8, bounce: 0.35) }
    /// 큰 숫자가 한 칸씩 올라감. 아주 짧게.
    public static var wrapCount: Animation { .snappy(duration: 0.1) }
}

/// 진동 세기. 화면은 `UIImpactFeedbackGenerator`를 직접 만들지 않고 `.sensoryFeedback`에 이 값을 넘긴다.
public enum DSHaptic {
    /// 단계 `level`(1~5)의 묵직함. 4 이상 heavy, 2~3 medium, 그 아래 light. 세기는 0.45에서 단계마다 0.11씩 오른다.
    public static func level(_ level: Int) -> SensoryFeedback {
        let weight: SensoryFeedback.Weight = level >= 4 ? .heavy : (level >= 2 ? .medium : .light)
        // 백분의 일로 맞춰 0.56 같은 값이 그대로 나오게 한다.
        let intensity = (min(1, 0.45 + Double(level) * 0.11) * 100).rounded() / 100
        return .impact(weight: weight, intensity: intensity)
    }
}

// MARK: - 코치마크 맥박

extension DSMotion {
    /// 코치마크가 비추는 자리의 테가 천천히 커졌다 줄어드는 한 번의 길이.
    public static var pulse: Animation { .easeInOut(duration: 0.8) }
}

/// 코치마크가 비추는 자리의 테. 둥근 사각 테가 천천히 밖으로 커졌다 돌아온다. 동작 줄이기면 멈춘 테.
/// 되풀이 움직임이라 이 파일에 둔다(ADR 0039).
public struct DSPulseRing: View {
    let cornerRadius: CGFloat
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(cornerRadius: CGFloat, color: Color) {
        self.cornerRadius = cornerRadius
        self.color = color
    }

    public var body: some View {
        if reduceMotion {
            ring(0)
        } else {
            Color.clear.phaseAnimator([0.0, 1.0]) { _, phase in
                ring(phase)
            } animation: { _ in
                DSMotion.pulse
            }
        }
    }

    private func ring(_ phase: Double) -> some View {
        let outset = 2 + 4 * phase
        return RoundedRectangle(cornerRadius: cornerRadius + outset)
            .stroke(color.opacity(1 - 0.45 * phase), lineWidth: 3)
            .padding(-outset)
    }
}

// MARK: - 코치마크 손가락

extension DSMotion {
    /// 코치마크 손가락이 한 번 눌렀다 떼는 길이.
    public static var tap: Animation { .easeInOut(duration: 0.55) }
}

/// 코치마크가 누를 자리를 가리키는 손가락. 손끝이 `point`에 닿고, 톡톡 누르는 움직임을 되풀이한다.
/// 누를 때 손끝 둘레에 물결이 퍼진다. 동작 줄이기거나 가리키기만 할 때(`isTapping` false)는 그 자리에 멈춘 손가락.
/// 되풀이 움직임이라 이 파일에 둔다(ADR 0039). 누름은 받지 않는다.
public struct DSTapHint: View {
    /// 손가락 그림 크기.
    static let size: CGFloat = 44
    /// SF Symbol 그림 안에서 손끝이 있는 자리(왼쪽 위에서 비율).
    static let tip = CGPoint(x: 0.3, y: 0.08)

    /// false면 누르지 않고 그 자리를 가리키기만 한다("이게 나누기예요").
    let isTapping: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isTapping: Bool = true) {
        self.isTapping = isTapping
    }

    public var body: some View {
        if reduceMotion || !isTapping {
            hand(0)
        } else {
            Color.clear.phaseAnimator([0.0, 1.0]) { _, phase in
                hand(phase)
            } animation: { _ in
                DSMotion.tap
            }
        }
    }

    /// 손끝 자리를 (0, 0)에 맞춘 손가락. 놓는 쪽은 `.position`이 아니라 `.offset`으로 손끝을 누를 자리에 둔다.
    private func hand(_ phase: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .stroke(DSColor.onCamera.opacity(0.9 * phase), lineWidth: 2)
                .frame(width: 10 + 26 * phase, height: 10 + 26 * phase)
                .offset(x: -(5 + 13 * phase), y: -(5 + 13 * phase))
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: Self.size))
                .foregroundStyle(DSColor.onCamera)
                .shadow(color: DSColor.camera.opacity(0.35), radius: 4, y: 2)
                .scaleEffect(1 - 0.12 * phase, anchor: UnitPoint(x: Self.tip.x, y: Self.tip.y))
                .offset(x: -Self.size * Self.tip.x, y: -Self.size * Self.tip.y + 6 * (1 - phase))
        }
        .frame(width: 0, height: 0, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 천천히 일렁이는 그라데이션 면. 한 화면에서 가장 먼저 눌러야 할 카드 하나에만 쓴다.
/// 동작 줄이기면 멈춘 그라데이션이다.
public struct DSShimmerSurface: ViewModifier {
    let colors: [Color]
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 한 바퀴 도는 시간(초).
    private static let period: Double = 7

    public func body(content: Content) -> some View {
        content.background {
            TimelineView(.animation(paused: reduceMotion)) { context in
                let turn = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate / Self.period
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: Self.points(turn: turn),
                    colors: Self.meshColors(colors)
                )
            }
            .clipShape(.rect(cornerRadius: cornerRadius))
        }
    }

    /// 가운데 점은 원을 그리고, 네 변의 가운데 점은 그 변을 따라서만 오간다. 그래서 테두리는 곧게 남는다.
    private static func points(turn: Double) -> [SIMD2<Float>] {
        let angle = turn * 2 * .pi
        func swing(_ shift: Double, _ size: Float) -> Float { Float(sin(angle + shift)) * size }
        let center = SIMD2<Float>(0.5 + swing(0, 0.2), 0.5 + swing(.pi / 2, 0.2))
        return [
            [0, 0], [0.5 + swing(1, 0.3), 0], [1, 0],
            [0, 0.5 + swing(2, 0.3)], center, [1, 0.5 + swing(3, 0.3)],
            [0, 1], [0.5 + swing(4, 0.3), 1], [1, 1],
        ]
    }

    /// 받은 색을 3×3 칸에 돌려 가며 채운다.
    private static func meshColors(_ colors: [Color]) -> [Color] {
        guard !colors.isEmpty else { return Array(repeating: .clear, count: 9) }
        let order = [0, 1, 2, 1, 2, 0, 2, 0, 1]
        return order.map { colors[$0 % colors.count] }
    }
}

extension View {
    /// 천천히 일렁이는 그라데이션을 바탕에 깐다(`DSShimmerSurface`).
    public func dsShimmerSurface(_ colors: [Color], cornerRadius: CGFloat) -> some View {
        modifier(DSShimmerSurface(colors: colors, cornerRadius: cornerRadius))
    }
}
