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
    /// "끌어 보세요"를 알리는 들썩임의 한 번 오르거나 내림. `dsNudge`가 되풀이한다.
    public static var nudge: Animation { .easeInOut(duration: 0.8) }
    /// 인생문장 카드가 뒤집힘(SEO-277). 느리게 돌고 끝에서 튕긴다.
    public static var flip: Animation { .spring(duration: 0.8, bounce: 0.25) }
    /// 인생문장 조각이 터져 흩어짐(SEO-277). 빠르게 나가 천천히 멈춘다.
    public static var burst: Animation { .easeOut(duration: 1.2) }
    /// 인생문장 카드 위를 빛 줄이 지나감(SEO-277). 같은 빠르기로 끝없이 되풀이한다.
    public static var shine: Animation { .linear(duration: 2.4).repeatForever(autoreverses: false) }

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

extension View {
    /// 켜져 있는 동안 위로 `distance`만큼 살짝 들썩이기를 되풀이한다(끌어 올릴 손잡이). 동작 줄이기면 움직이지 않는다.
    public func dsNudge(isActive: Bool, distance: CGFloat) -> some View {
        modifier(DSNudgeModifier(isActive: isActive, distance: distance))
    }
}

private struct DSNudgeModifier: ViewModifier {
    let isActive: Bool
    let distance: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moves = isActive && !reduceMotion
        content.phaseAnimator([false, true]) { view, isUp in
            view.offset(y: moves && isUp ? -distance : 0)
        } animation: { _ in
            DSMotion.nudge
        }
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

// MARK: - 울림 장과 인생문장 순간 연출(SEO-284)

extension DSMotion {
    /// 튀어 오름. 울림 단계 이름이 바뀔 때. 빠르게 넘쳤다가 돌아온다.
    public static var pop: Animation { .spring(duration: 0.35, bounce: 0.45) }
    /// 나타나며 튀어 오름. 감정 칩이 하나씩 나올 때(`dsPopIn`). `pop`보다 조금 길고 더 튄다.
    public static var popIn: Animation { .spring(duration: 0.45, bounce: 0.5) }
    /// 크게 튀어 오름. 인생문장 제목이 커지며 나타날 때.
    public static var popLarge: Animation { .spring(duration: 0.6, bounce: 0.45) }
    /// 눌러 고를 때 통통 튐. 감정 칩을 켜고 끌 때.
    public static var popPress: Animation { .spring(duration: 0.3, bounce: 0.5) }
    /// 끌기 시작할 때 손잡이가 커짐. 살짝 튄다.
    public static var grab: Animation { .spring(duration: 0.25, bounce: 0.3) }
    /// 놓은 뒤 제자리로 맞춰짐. 빛 기둥을 놓으면 채움이 단계 높이로 내려앉고 칩이 나올 때.
    public static var settle: Animation { .spring(duration: 0.45, bounce: 0.3) }
    /// 키보드와 같이 움직임. 키보드가 오르내릴 때 함께 바뀌는 것(울림 장 쓰기 모드에서 기둥과 칩이 빠질 때).
    /// iOS 키보드의 튀지 않는 스프링을 흉내 내어 두 움직임이 따로 놀지 않는다.
    public static var keyboard: Animation { .interpolatingSpring(mass: 3, stiffness: 1000, damping: 500) }
    /// 쓰기 모드의 두 단계 사이 늦춤. 먼저 흐려지는 것(`writingFade`)이 끝난 뒤 자리를 접는다.
    public static var writingStep: Duration { .milliseconds(120) }
    /// 쓰기 모드에 들 때 칸 둘레를 비우는 빠른 흐림. 키보드가 막대를 밀어 올리기 전에 끝난다.
    public static var writingFade: Animation { .easeOut(duration: 0.1) }
    /// 장 넘김. 울림 장이 다음 문장으로 넘어갈 때.
    public static var stage: Animation { .spring(duration: 0.55, bounce: 0.12) }
    /// 바탕이 어두워짐. 인생문장 순간이 덮일 때.
    public static var dim: Animation { .easeInOut(duration: 0.4) }

    /// 칩이 하나씩 튀어 오를 때 앞 칩과의 간격(초).
    public static var popStagger: Double { 0.045 }
    /// `index`번째(0부터) 칩이 튀어 오르기 시작하는 늦춤(초).
    public static func popDelay(index: Int) -> Double { Double(max(index, 0)) * popStagger }

    /// 흐르는 바탕(`DSDriftClock`)이 한쪽으로 기우는 최대 폭. 그라디언트 점 좌표(0...1) 단위.
    public static var driftAmplitude: Double { 0.06 }
    /// 흐르는 바탕의 빠르기(초당 라디안). 한 번 오가는 데 10초쯤.
    static var driftSpeed: Double { 0.6 }

    /// 흐르는 바탕의 `time`(초) 때 기울기. `-driftAmplitude...driftAmplitude`. 동작 줄이기면 늘 0(멈춤).
    public static func drift(at time: TimeInterval, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : sin(time * driftSpeed) * driftAmplitude
    }
}

extension DSTransition {
    /// 튀어 오르며 나타나고 흐려지며 사라짐. 울림 단계 이름. 작게 아래에서 시작해 제자리로 커진다.
    public static var pop: AnyTransition {
        DSMotion.isReduced
            ? .opacity
            : .asymmetric(
                insertion: .scale(scale: 0.6, anchor: .leading).combined(with: .opacity)
                    .combined(with: .offset(y: DSSpacing.s3)),
                removal: .opacity)
    }

    /// 아래에서 올라오며 나타남. 울림 장의 다음 버튼.
    public static var lift: AnyTransition {
        DSMotion.isReduced ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }
}

// MARK: - 결산 장

// 독서 끝 요약의 결산 장(SummaryView). 곡선과 진동은 시제품(`FlowPrototypeView` WrapStage, `ProtoHaptics`) 그대로다.

extension DSMotion {
    /// 결산 장에 들어오면 막대가 자라고 카드가 떠오름. 느리게 크게 튕긴다.
    public static var wrapGrow: Animation { .spring(duration: 0.8, bounce: 0.35) }
    /// 첫 장 큰 숫자가 한 칸씩 올라감. 아주 짧게.
    public static var wrapCount: Animation { .snappy(duration: 0.1) }
    /// 장이 바뀔 때 아래 "마치기" 캡슐 색과 안내가 바뀜.
    public static var wrapBar: Animation { .easeInOut(duration: 0.3) }
    /// "위로 넘겨 다음 장" 안내가 들썩이는 한 번 오르거나 내림. `dsBob`이 되풀이한다.
    public static var wrapHint: Animation { .easeInOut(duration: 0.7) }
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

extension View {
    /// 나타날 때 아래에서 작게 시작해 튀어 오른다(`DSMotion.popIn`). `index`번째(0부터)는 `DSMotion.popDelay`만큼 늦게.
    /// 감정 칩처럼 여러 개가 하나씩 나올 때 쓴다. 동작 줄이기면 늦춤 없이 흐려지며 나타난다.
    public func dsPopIn(index: Int = 0) -> some View {
        modifier(DSPopInModifier(index: index))
    }
}

/// 천천히 흐르는 바탕의 시계. 매 화면 그릴 때 `DSMotion.drift` 값을 넘긴다. 동작 줄이기면 멈추고 0을 넘긴다.
public struct DSDriftClock<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let isPaused: Bool
    private let content: (Double) -> Content

    /// `isPaused`면 흐름을 그 자리에 멈춘다(그리기를 줄여야 할 때, 예: 글을 쓰는 동안).
    public init(isPaused: Bool = false, @ViewBuilder content: @escaping (Double) -> Content) {
        self.isPaused = isPaused
        self.content = content
    }

    public var body: some View {
        TimelineView(.animation(paused: reduceMotion || isPaused)) { context in
            content(DSMotion.drift(at: context.date.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion))
        }
    }
}

private struct DSPopInModifier: ViewModifier {
    private static let startOffset: CGFloat = 26
    private static let startScale: CGFloat = 0.6

    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    func body(content: Content) -> some View {
        let moves = !reduceMotion
        content
            .offset(y: isShown || !moves ? 0 : Self.startOffset)
            .scaleEffect(isShown || !moves ? 1 : Self.startScale)
            .opacity(isShown ? 1 : 0)
            .onAppear {
                let animation = moves ? DSMotion.popIn.delay(DSMotion.popDelay(index: index)) : DSMotion.fade
                withAnimation(animation) { isShown = true }
            }
    }
}

extension View {
    /// 켜져 있는 동안 위로 `distance`만큼 `animation`의 빠르기로 들썩이기를 되풀이한다. 동작 줄이기면 움직이지 않는다.
    public func dsBob(isActive: Bool, distance: CGFloat, animation: Animation) -> some View {
        modifier(DSBobModifier(isActive: isActive, distance: distance, animation: animation))
    }
}

private struct DSBobModifier: ViewModifier {
    let isActive: Bool
    let distance: CGFloat
    let animation: Animation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moves = isActive && !reduceMotion
        content.phaseAnimator([false, true]) { view, isUp in
            view.offset(y: moves && isUp ? -distance : 0)
        } animation: { _ in
            animation
        }
    }
}
