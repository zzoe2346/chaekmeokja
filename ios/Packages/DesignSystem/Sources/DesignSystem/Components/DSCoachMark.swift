import SwiftUI

/// 코치마크에서 비춘 자리를 눌렀을 때.
public enum DSCoachHole: Equatable {
    /// 아래 화면이 그대로 받는다. 사용자가 직접 해 봐야 넘어가는 단계.
    case passThrough
    /// 아래 화면에 닿지 않고 코치마크가 받는다(`onHoleTap`).
    case intercept
}

/// 코치마크 안내 카드를 비춘 자리의 어느 쪽에 둘지.
public enum DSCoachTipEdge: Equatable {
    /// 비춘 자리가 화면 아래쪽이면 위에, 위쪽이면 아래에.
    case auto
    /// 늘 비춘 자리 아래. 비춘 자리 위의 내용을 가리면 안 될 때.
    case below
}

/// 코치마크: 화면을 어둡게 가리고 한 곳(`hole`)만 비춘 뒤 그 곁에 안내 카드(`tip`)를 띄운다.
///
/// `hole`은 전역 좌표(`.global`)다. 덮개는 안전 영역을 무시하고 놓여 자기 전역 위치를 빼서 그린다.
/// 비춘 자리 밖을 누르면 아무 일도 일어나지 않는다(아래 화면에 닿지 않는다).
/// `hole`이 nil이면 화면 전체를 가리고 카드는 가운데에 놓인다.
public struct DSCoachMark<Tip: View>: View {
    let hole: CGRect?
    let cornerRadius: CGFloat
    let holeMode: DSCoachHole
    let onHoleTap: () -> Void
    /// 손가락이 누를 자리(전역 좌표). nil이면 손가락이 없다.
    let tapPoint: CGPoint?
    /// false면 손가락이 누르지 않고 가리키기만 한다.
    let isTapping: Bool
    let tipEdge: DSCoachTipEdge
    let tip: Tip

    @State private var tipHeight: CGFloat = 0

    /// 카드와 비춘 자리 사이.
    private static var gap: CGFloat { DSSpacing.s4 }

    public init(
        hole: CGRect?,
        cornerRadius: CGFloat = DSRadius.xl,
        holeMode: DSCoachHole = .passThrough,
        onHoleTap: @escaping () -> Void = {},
        tapPoint: CGPoint? = nil,
        isTapping: Bool = true,
        tipEdge: DSCoachTipEdge = .auto,
        @ViewBuilder tip: () -> Tip
    ) {
        self.hole = hole
        self.cornerRadius = cornerRadius
        self.holeMode = holeMode
        self.onHoleTap = onHoleTap
        self.tapPoint = tapPoint
        self.isTapping = isTapping
        self.tipEdge = tipEdge
        self.tip = tip()
    }

    public var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let size = proxy.size
            let local = hole.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }
            ZStack(alignment: .topLeading) {
                scrim(size: size, hole: local)
                if let local {
                    DSPulseRing(cornerRadius: cornerRadius, color: DSColor.onCamera)
                        .frame(width: local.width, height: local.height)
                        .offset(x: local.minX, y: local.minY)
                        .allowsHitTesting(false)
                    if holeMode == .intercept {
                        Button(action: onHoleTap) {
                            Color.clear.contentShape(.rect(cornerRadius: cornerRadius))
                        }
                        .buttonStyle(.plain)
                        .frame(width: local.width, height: local.height)
                        .offset(x: local.minX, y: local.minY)
                    }
                }
                if let tapPoint {
                    DSTapHint(isTapping: isTapping)
                        .offset(x: tapPoint.x - origin.x, y: tapPoint.y - origin.y)
                }
                tip
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        tipHeight = $0
                    }
                    .frame(width: max(0, size.width - DSSpacing.s6 * 2))
                    .offset(x: DSSpacing.s6, y: tipY(size: size, hole: local))
            }
            // 비춘 자리가 바뀌면(아래 화면이 다시 배치되거나 단계가 바뀌면) 덮개 구멍·테·카드가 함께 미끄러진다.
            // 구멍만 건너뛰고 테가 따라가면 깜빡여 보인다.
            .dsAnimation(value: hole)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    /// 비춘 자리가 화면 아래쪽이면 카드를 위에, 위쪽이면 아래에 둔다(`tipEdge`가 `.below`면 늘 아래). 화면 밖으로 나가지 않게 자른다.
    private func tipY(size: CGSize, hole: CGRect?) -> CGFloat {
        guard let hole else { return (size.height - tipHeight) / 2 }
        let top = DSSpacing.s8 * 2
        let bottom = size.height - tipHeight - DSSpacing.s8
        let above = tipEdge == .auto && hole.midY > size.height / 2
        let y = above ? hole.minY - Self.gap - tipHeight : hole.maxY + Self.gap
        return min(max(y, top), max(top, bottom))
    }

    /// 어두운 덮개. 비춘 자리만 뚫려 있고, 뚫린 자리는 누름이 아래로 지나간다.
    private func scrim(size: CGSize, hole: CGRect?) -> some View {
        let shape = DSCoachScrimShape(hole: hole, cornerRadius: cornerRadius)
        return
            shape
            .fill(DSColor.cameraScrimLight, style: FillStyle(eoFill: true))
            .contentShape(shape, eoFill: true)
            .onTapGesture {}
            .accessibilityHidden(true)
    }

    static func scrimPath(size: CGSize, hole: CGRect?, cornerRadius: CGFloat) -> Path {
        var path = Path(CGRect(origin: .zero, size: size))
        if let hole {
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        }
        return path
    }
}

/// 코치마크 안내 카드. 단계("1 / 5"), 제목, 본문, 아래 버튼 줄(왼쪽 글자 버튼 건너뛰기, 오른쪽 주 버튼).
/// 안내마다 건너뛰기는 늘 같은 자리·같은 모양이다.
///
/// `actions`는 기본값을 두지 않고, 버튼 없는 카드도 `{ EmptyView() }`를 넘긴다. 기본값이나 버튼 없는 init이 있으면
/// 뒤에 붙인 클로저가 앞의 `onSkip`에 붙어 버튼이 사라진다.
public struct DSCoachTip<Actions: View>: View {
    let step: String?
    let title: String
    let message: String?
    let skipTitle: String?
    let onSkip: () -> Void
    let actions: Actions

    public init(
        step: String? = nil,
        title: String,
        message: String? = nil,
        skipTitle: String? = nil,
        onSkip: @escaping () -> Void = {},
        @ViewBuilder actions: () -> Actions
    ) {
        self.step = step
        self.title = title
        self.message = message
        self.skipTitle = skipTitle
        self.onSkip = onSkip
        self.actions = actions()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1 + 2) {
            if let step {
                Text(step)
                    .dsTextStyle(.wrapBarName)
                    .foregroundStyle(DSColor.brand)
                    .monospacedDigit()
            }
            Text(title)
                .dsTextStyle(.itemTitle)
                .foregroundStyle(DSColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: DSSpacing.s2) {
                if let skipTitle {
                    Button(skipTitle, action: onSkip)
                        .dsText()
                }
                Spacer(minLength: 0)
                actions
            }
        }
        .padding(.horizontal, DSSpacing.s4 + 2)
        .padding(.vertical, DSSpacing.s4)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.xl - 4))
        .dsShadow(DSShadow.cover)
        .accessibilityElement(children: .contain)
    }
}

/// 코치마크의 위로 넘기기 화살표. 위로 흔들리기를 되풀이한다.
public struct DSSwipeUpArrow: View {
    public init() {}

    public var body: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: DSCoachSwipeArrowMetrics.size, weight: .semibold))
            .symbolEffect(.wiggle.up.byLayer, options: .repeat(.continuous))
            .accessibilityHidden(true)
    }
}

/// 넘기기 화살표 크기.
enum DSCoachSwipeArrowMetrics {
    static let size: CGFloat = 44
}

/// 코치마크 덮개 모양. 구멍(`hole`)이 움직이면 사이 값으로 그려 구멍이 미끄러진다.
struct DSCoachScrimShape: Shape {
    var hole: CGRect?
    var cornerRadius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            let rect = hole ?? .zero
            return AnimatablePair(
                AnimatablePair(rect.minX, rect.minY), AnimatablePair(rect.width, rect.height))
        }
        set {
            guard hole != nil else { return }
            hole = CGRect(
                x: newValue.first.first, y: newValue.first.second, width: newValue.second.first,
                height: newValue.second.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        DSCoachMark<EmptyView>.scrimPath(size: rect.size, hole: hole, cornerRadius: cornerRadius)
    }
}
