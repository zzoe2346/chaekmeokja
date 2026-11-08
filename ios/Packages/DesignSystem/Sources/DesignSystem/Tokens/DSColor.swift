import SwiftUI
import UIKit

/// `tokens.json`의 색 토큰. 이름은 토큰 이름 그대로다. `danger`는 `role: .destructive`로 쓰므로 두지 않는다.
public enum DSColorToken: String, CaseIterable, Sendable {
    case bg
    case surface
    case surfaceSunken = "surface-sunken"
    case separator
    case ink
    case inkSecondary = "ink-secondary"
    case inkTertiary = "ink-tertiary"
    case controlOff = "control-off"
    case action
    case onAction = "on-action"
    case brand
    case brandTint = "brand-tint"
    case onBrand = "on-brand"
    case warning
    case warningTint = "warning-tint"

    /// 화면 모드와 대비 설정에 따라 바뀌는 색. 시스템 색 토큰은 시스템 색, 커스텀 토큰은 패키지 에셋이다.
    public var uiColor: UIColor {
        switch self {
        case .bg: .systemGroupedBackground
        case .surface: .secondarySystemGroupedBackground
        case .surfaceSunken: .systemGray5
        case .separator: .separator
        case .ink, .action: .label
        case .inkTertiary: .secondaryLabel
        case .controlOff: .systemGray
        case .onAction: .systemBackground
        case .inkSecondary, .brand, .brandTint, .onBrand, .warning, .warningTint:
            UIColor(named: rawValue, in: .module, compatibleWith: nil) ?? .label
        }
    }

    public var color: Color { Color(uiColor: uiColor) }
}

/// 컴포넌트와 화면이 쓰는 색. 색 값을 직접 쓰지 않고 이 이름을 쓴다.
public enum DSColor {
    public static let bg = DSColorToken.bg.color
    public static let surface = DSColorToken.surface.color
    public static let surfaceSunken = DSColorToken.surfaceSunken.color
    public static let separator = DSColorToken.separator.color
    public static let ink = DSColorToken.ink.color
    public static let inkSecondary = DSColorToken.inkSecondary.color
    public static let inkTertiary = DSColorToken.inkTertiary.color
    public static let controlOff = DSColorToken.controlOff.color
    public static let action = DSColorToken.action.color
    public static let onAction = DSColorToken.onAction.color
    public static let brand = DSColorToken.brand.color
    public static let brandTint = DSColorToken.brandTint.color
    public static let onBrand = DSColorToken.onBrand.color
    public static let warning = DSColorToken.warning.color
    public static let warningTint = DSColorToken.warningTint.color
}
