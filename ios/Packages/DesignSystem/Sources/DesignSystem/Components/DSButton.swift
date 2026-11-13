import SwiftUI

/// 버튼 세 갈래(`design-system.md` "Button"). 모두 캡슐 모양이다. 글자 버튼은 `dsText()`.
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
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        sized(styled(content))
            .font(.headline)
            .buttonBorderShape(kind.borderShape)
            .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
    }

    /// 화면 아래에 하나뿐인 주요 버튼은 좌우 여백 안에서 가로를 채운다(QA6-05).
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
            content
                .buttonStyle(.borderedProminent)
                .tint(DSColor.action)
                .foregroundStyle(DSColor.onAction)
                .controlSize(.large)
                .frame(minHeight: kind.minHeight)
        case .secondary:
            content
                .buttonStyle(.borderedProminent)
                .tint(DSButtonKind.secondaryTint(onSurface: onSurface).color)
                .foregroundStyle(DSColor.ink)
                .controlSize(.large)
        case .glass(let prominent):
            if prominent {
                // 다크 모드 강조색은 밝아서 흰 글자가 묻힌다. on-brand 글자로 4.5:1을 지킨다(QA4-02).
                // 비활성이면 바탕이 회색이 되므로 글자도 시스템 비활성 색에 맡긴다(QA5-01).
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

    /// 화면 아래에 하나뿐인 주요 버튼. 좌우 여백 안에서 가로를 채운다(QA6-05).
    public func dsPrimary(fullWidth: Bool) -> some View {
        modifier(DSButtonModifier(kind: .primary, fullWidth: fullWidth))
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
    public func dsText() -> some View { buttonStyle(DSTextButtonStyle()) }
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
