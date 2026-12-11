import SwiftUI

/// 버튼 세 갈래. 모두 캡슐 모양이다. 글자 버튼은 `dsText()`.
public enum DSButtonKind: Equatable, Sendable {
    /// 본문 주요 버튼. `action` 면, `on-action` 글자, 높이 50pt.
    case primary
    /// 본문 보조 버튼. `surface` 면, `ink` 글자.
    case secondary
    /// 본문 위에 떠 있는 유리 버튼. `prominent`면 강조색 틴트(화면당 하나).
    case glass(prominent: Bool)

    public var borderShape: ButtonBorderShape { .capsule }

    /// 보조 버튼 면. 흰 카드(`surface`) 위는 `surface-sunken`이라 버튼이 카드에 묻히지 않는다.
    public static func secondaryTint(onSurface: Bool) -> DSColorToken {
        onSurface ? .surfaceSunken : .surface
    }

    /// 주요 버튼만 높이 50pt. 나머지는 누를 수 있는 최소 크기.
    public var minHeight: CGFloat {
        switch self {
        case .primary: DSSize.primaryButtonHeight
        case .secondary, .glass: DSSpacing.tapMin
        }
    }
}

private struct DSButtonModifier: ViewModifier {
    let kind: DSButtonKind
    var fullWidth = false
    var onSurface = false
    /// 주요 버튼 면 색. nil이면 `action`.
    var tint: Color?
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        sized(styled(content))
            .font(.headline)
            .buttonBorderShape(kind.borderShape)
            .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
    }

    /// 화면 아래에 하나뿐인 주요 버튼은 좌우 여백 안에서 가로를 채운다.
    @ViewBuilder
    private func sized(_ view: some View) -> some View {
        if fullWidth {
            view.buttonSizing(.flexible).frame(maxWidth: .infinity)
        } else {
            view
        }
    }

    @ViewBuilder
    private func styled(_ content: Content) -> some View {
        switch kind {
        case .primary:
            if isEnabled {
                content
                    .buttonStyle(.borderedProminent)
                    .tint(tint ?? DSColor.action)
                    .foregroundStyle(DSColor.onAction)
                    .controlSize(.large)
                    .frame(minHeight: kind.minHeight)
            } else {
                // 시스템의 꺼진 모양은 옅은 면에 흰 글자가 묻힌다. 캡슐처럼 `surface-sunken` 면과 `ink-tertiary` 글자.
                content
                    .buttonStyle(DSPrimaryOffStyle(minHeight: kind.minHeight, fullWidth: fullWidth))
            }
        case .secondary:
            content
                .buttonStyle(.borderedProminent)
                .tint(DSButtonKind.secondaryTint(onSurface: onSurface).color)
                .foregroundStyle(DSColor.ink)
                .controlSize(.large)
        case .glass(let prominent):
            if prominent {
                // 다크 모드 강조색은 밝아서 흰 글자가 묻힌다. on-brand 글자로 4.5:1을 지킨다.
                // 비활성이면 바탕이 회색이 되므로 글자도 시스템 비활성 색에 맡긴다.
                content.buttonStyle(.glassProminent).controlSize(.large)
                    .foregroundStyle(isEnabled ? AnyShapeStyle(DSColor.onBrand) : AnyShapeStyle(.secondary))
            } else {
                content.buttonStyle(.glass).controlSize(.large)
            }
        }
    }
}

extension View {
    /// 본문 주요 버튼. 화면당 하나.
    public func dsPrimary() -> some View { modifier(DSButtonModifier(kind: .primary)) }

    /// 화면 아래에 하나뿐인 주요 버튼. 좌우 여백 안에서 가로를 채운다.
    public func dsPrimary(fullWidth: Bool) -> some View {
        modifier(DSButtonModifier(kind: .primary, fullWidth: fullWidth))
    }

    /// 면 색을 바꾼 화면 아래 주요 버튼. 울림 장의 인생문장 단계처럼 그 장의 색을 따를 때만 쓴다.
    /// 글자는 `onAction`이라 `tint`는 밝은 색(금색, 어두운 모드의 brand)이어야 한다.
    public func dsPrimary(fullWidth: Bool, tint: Color) -> some View {
        modifier(DSButtonModifier(kind: .primary, fullWidth: fullWidth, tint: tint))
    }

    /// 본문 보조 버튼.
    public func dsSecondary() -> some View { modifier(DSButtonModifier(kind: .secondary)) }

    /// 보조 버튼. `onSurface`면 흰 카드 위에 놓는 `surface-sunken` 면.
    public func dsSecondary(onSurface: Bool) -> some View {
        modifier(DSButtonModifier(kind: .secondary, onSurface: onSurface))
    }

    /// 떠 있는 유리 버튼. 색 입힌 유리(`prominent: true`)는 화면당 하나.
    public func dsGlass(prominent: Bool = false) -> some View {
        modifier(DSButtonModifier(kind: .glass(prominent: prominent)))
    }

    /// 글자 버튼. 덜 쓰는 길(건너뛰기, 직접 입력하기, 실행 취소). 강조색 글자, 배경 없음.
    /// 아래 막대(`dsBottomBar`)와 띠 안에서만 쓴다. 본문 동작은 `dsCapsule`.
    public func dsText() -> some View { buttonStyle(DSTextButtonStyle()) }

    /// 본문 안 "지금 할 일" 캡슐 버튼. 라벨은 늘 아이콘을 붙인 `Label`이다(칩과 구분).
    /// 옅음(`.tint`)이 기본이고, 꽉 찬 캡슐(`.filled`)은 그 칸에서 가장 중요한 하나만 쓴다.
    /// 아래 막대 주 버튼이 켜진 화면에서는 옅음만 쓴다.
    public func dsCapsule(_ kind: DSCapsuleKind = .tint) -> some View {
        buttonStyle(DSCapsuleButtonStyle(kind: kind))
    }
}

/// 1초 넘게 걸리는 일을 하는 주 버튼의 라벨. 도는 동안 글자 옆에 작은 돌림표를 붙인다.
/// 버튼을 끄는 것은 화면이 `.disabled`로 따로 한다. 글자는 그대로 두어 버튼 폭이 흔들리지 않는다.
public struct DSBusyLabel: View {
    let title: String
    let isBusy: Bool

    public init(_ title: String, isBusy: Bool) {
        self.title = title
        self.isBusy = isBusy
    }

    /// 돌림표를 그리는지.
    public var showsSpinner: Bool { isBusy }

    public var body: some View {
        // 돌림표는 글자 오른쪽 바깥에 겹쳐 그린다. 자리를 차지하지 않아 나타나도 글자가 옆으로 밀리지 않는다.
        Text(title)
            .overlay(alignment: .trailing) {
                if showsSpinner {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.secondary)
                        .fixedSize()
                        .alignmentGuide(.trailing) { $0[.leading] - DSSpacing.s2 }
                        .transition(DSTransition.fade)
                }
            }
            .dsAnimation(value: isBusy)
    }
}

/// 기다리는 동안 아이콘 자리에 돌림표를 보이는 아이콘. 아이콘과 돌림표를 겹쳐 두어
/// 돌 때와 안 돌 때 크기가 같다. 버튼 글자 옆 아이콘(`Label`의 icon)이나 아이콘만 있는 버튼에 쓴다.
public struct DSBusyIcon: View {
    let systemName: String
    let isBusy: Bool
    let spinnerTint: Color?

    /// `spinnerTint`가 nil이면 시스템 기본 색 돌림표.
    public init(systemName: String, isBusy: Bool, spinnerTint: Color? = nil) {
        self.systemName = systemName
        self.isBusy = isBusy
        self.spinnerTint = spinnerTint
    }

    /// 돌림표를 그리는지.
    public var showsSpinner: Bool { isBusy }

    public var body: some View {
        ZStack {
            Image(systemName: systemName)
                .opacity(isBusy ? 0 : 1)
            ProgressView()
                .controlSize(.small)
                .tint(spinnerTint)
                .opacity(isBusy ? 1 : 0)
                .accessibilityHidden(!isBusy)
        }
        .dsAnimation(value: isBusy)
    }
}

/// 기다리는 동안 글자 자리에 돌림표를 보이는 글자. 글자와 돌림표를 겹쳐 두어
/// 돌 때와 안 돌 때 크기가 같다. 좁은 자리의 짧은 캡슐(제목 칸 안 "검색")에 쓴다.
public struct DSBusyText: View {
    let title: String
    let isBusy: Bool

    public init(_ title: String, isBusy: Bool) {
        self.title = title
        self.isBusy = isBusy
    }

    /// 돌림표를 그리는지.
    public var showsSpinner: Bool { isBusy }

    public var body: some View {
        ZStack {
            Text(title)
                .opacity(isBusy ? 0 : 1)
            ProgressView()
                .controlSize(.small)
                .opacity(isBusy ? 1 : 0)
                .accessibilityHidden(!isBusy)
        }
        .dsAnimation(value: isBusy)
    }
}

/// 본문 캡슐 버튼 두 갈래.
public enum DSCapsuleKind: Equatable, Sendable {
    /// 옅음. `brand-tint` 면, `brand` 글자.
    case tint
    /// 꽉 참. `brand` 면, `on-brand` 글자.
    case filled

    /// 뷰가 그리는 값.
    public struct Parts: Equatable, Sendable {
        public let foreground: DSColorToken
        public let background: DSColorToken
        /// 보이는 높이.
        public let height: CGFloat
        /// 누르는 칸 높이.
        public let tapHeight: CGFloat
        /// 아이콘을 늘 그리는지(`Label`을 글자와 아이콘으로).
        public let showsIcon: Bool
    }

    public var parts: Parts {
        switch self {
        case .tint:
            Parts(
                foreground: .brand, background: .brandTint, height: DSSize.capsuleHeight,
                tapHeight: DSSpacing.tapMin, showsIcon: true)
        case .filled:
            Parts(
                foreground: .onBrand, background: .brand, height: DSSize.capsuleHeight,
                tapHeight: DSSpacing.tapMin, showsIcon: true)
        }
    }
}

/// 꺼진 주요 버튼. 켜진 모양(`.borderedProminent`, `.large`)과 같은 높이와 모서리.
private struct DSPrimaryOffStyle: ButtonStyle {
    let minHeight: CGFloat
    let fullWidth: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(DSColor.inkTertiary)
            // 시스템 `.borderedProminent` + `.large`의 안쪽 여백. 같아야 꺼지고 켜질 때 크기가 그대로다(`PrimaryOffSizeTests`).
            .padding(.horizontal, 20)
            .padding(.vertical, 15)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: minHeight)
            .background(DSColor.surfaceSunken, in: .capsule)
    }
}

/// 캡슐 버튼. 보이는 높이는 34pt, 누르는 칸은 위아래로 넓혀 44pt. 모서리는 캡슐.
/// 꺼지면 `surface-sunken` 면과 `ink-tertiary` 글자. 누름은 면 전체가 눌리는 부품과 같은 줄어듦.
public struct DSCapsuleButtonStyle: ButtonStyle {
    let kind: DSCapsuleKind
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(kind: DSCapsuleKind) {
        self.kind = kind
    }

    public func makeBody(configuration: Configuration) -> some View {
        let parts = kind.parts
        let isPressed = configuration.isPressed
        configuration.label
            .labelStyle(DSCapsuleLabelStyle(showsIcon: parts.showsIcon))
            .dsTextStyle(.body)
            .fontWeight(.semibold)
            .foregroundStyle(isEnabled ? parts.foreground.color : DSColor.inkTertiary)
            .padding(.horizontal, DSSpacing.s3)
            .frame(minHeight: parts.height)
            .background(isEnabled ? parts.background.color : DSColor.surfaceSunken, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(isPressed && !reduceMotion ? DSMotion.pressedScale : 1)
            .opacity(isPressed ? DSMotion.pressedOpacity : 1)
            .dsAnimation(DSMotion.press, value: isPressed)
            // 보이는 면은 34pt로 두고 누르는 칸만 44pt로 넓힌다.
            .frame(minHeight: parts.tapHeight)
            .contentShape(.rect)
    }
}

/// 캡슐 라벨. 아이콘과 글자를 함께 그린다.
private struct DSCapsuleLabelStyle: LabelStyle {
    let showsIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DSSpacing.s1) {
            if showsIcon {
                configuration.icon
                    .imageScale(.small)
            }
            configuration.title
        }
    }
}

/// 글자만 있는 버튼. 보이는 크기는 그대로 두고 누르는 높이만 44pt로 넓힌다.
public struct DSTextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(DSColor.inkTertiary))
            .opacity(configuration.isPressed ? 0.5 : 1)
            .frame(minHeight: DSSpacing.tapMin)
            .contentShape(.rect)
    }
}
