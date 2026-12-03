import SwiftUI
import UIKit

/// 색 토큰. 이름은 토큰 이름 그대로다. `danger`는 `role: .destructive`로 쓰므로 두지 않는다.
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
    /// `brandTint`보다 한 단계 진한 초록 면. 오늘의 문장 카드(SEO-256). brand 글자와 4.5:1 이상.
    case brandTintStrong = "brand-tint-strong"
    case onBrand = "on-brand"
    case warning
    case warningTint = "warning-tint"
    /// 인생문장(울림 마지막 단계) 면. 인생문장에만 쓴다(SEO-274). 글자는 `ink`.
    case lifeGold = "life-gold"
    /// 인생문장 테두리와 빛 기둥 채움 끝(SEO-274).
    case lifeGoldLine = "life-gold-line"
    /// 책 색 면(`BookTintHeader`) 위 글자. 책 색은 모든 변형에서 흰 글자와 4.5:1 이상이라 화면 모드와 상관없이 같다.
    case onBook = "on-book"
    /// 책 색 면 위 흐린 글자(저자).
    case onBookSecondary = "on-book-secondary"
    /// 책 색 면 위 칩 바탕.
    case onBookFill = "on-book-fill"

    // 결산 장(독서 끝 요약) 울림 막대 다섯 색. 장 바탕이 화면 모드와 상관없이 같아 라이트·다크가 같은 값이다.
    // 값은 시제품(`FlowPrototypeView` WrapStage)의 막대 색 그대로다.
    /// 울림 1(스쳐 감) 막대.
    case wrapLevel1 = "wrap-level-1"
    /// 울림 2(머묾) 막대.
    case wrapLevel2 = "wrap-level-2"
    /// 울림 3(스며듦) 막대.
    case wrapLevel3 = "wrap-level-3"
    /// 울림 4(새겨짐) 막대.
    case wrapLevel4 = "wrap-level-4"
    /// 울림 5(인생문장) 막대.
    case wrapLevel5 = "wrap-level-5"

    /// 화면 모드와 대비 설정에 따라 바뀌는 색. 값은 패키지 에셋(`Colors.xcassets`)에 라이트·다크·대비 증가로 두고,
    /// 기준은 캔버스 `sot.css`의 `:root`·`.t-dark`다(SEO-249). 대비 증가 값은 캔버스에 없어 앱이 정했다.
    public var uiColor: UIColor {
        switch self {
        case .onBook: .white
        case .onBookSecondary: .white.withAlphaComponent(0.82)
        case .onBookFill: .white.withAlphaComponent(0.14)
        default: UIColor(named: assetName, in: .module, compatibleWith: nil) ?? .label
        }
    }

    /// 에셋 이름. 주 버튼(`action`)은 캔버스대로 brand 초록이다.
    private var assetName: String {
        switch self {
        case .action: DSColorToken.brand.rawValue
        case .onAction: DSColorToken.onBrand.rawValue
        default: rawValue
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
    public static let brandTintStrong = DSColorToken.brandTintStrong.color
    public static let onBrand = DSColorToken.onBrand.color
    public static let warning = DSColorToken.warning.color
    public static let warningTint = DSColorToken.warningTint.color
    public static let lifeGold = DSColorToken.lifeGold.color
    public static let lifeGoldLine = DSColorToken.lifeGoldLine.color
    public static let onBook = DSColorToken.onBook.color
    public static let onBookSecondary = DSColorToken.onBookSecondary.color
    public static let onBookFill = DSColorToken.onBookFill.color

    // MARK: 카메라·원본 사진 보기

    // 카메라 미리보기와 사진 위에 그리므로 라이트·다크가 같은 값이다.

    /// 카메라·사진 보기 바탕.
    public static let camera = Color.black
    /// 카메라·사진 위 글자와 아이콘. 가이드 그림의 번쩍임에도 쓴다.
    public static let onCamera = Color.white
    /// 카메라 위 흐린 글자.
    public static let onCameraSecondary = Color.white.opacity(0.75)
    /// 셔터 바깥 테.
    public static let onCameraTertiary = Color.white.opacity(0.5)
    /// 카메라 위 덮개(옅음).
    public static let cameraScrimLight = Color.black.opacity(0.35)
    /// 카메라 위 덮개(보통).
    public static let cameraScrim = Color.black.opacity(0.6)
    /// 카메라 위 덮개(짙음).
    public static let cameraScrimHeavy = Color.black.opacity(0.85)

    // MARK: 울림 장

    /// 울림 장(되짚어 보기 뒤 문장마다 울림을 남기는 단계, SEO-275) 바탕. 이 흐름에만 쓴다.
    /// 화면 모드와 상관없이 검정이고, 그 위의 글자와 부품은 어두운 모드 토큰을 쓴다.
    public static let night = Color.black

    // MARK: 가이드 그림의 형광펜

    /// 형광펜으로 칠한 자리.
    public static let highlighter = Color.yellow.opacity(0.55)
    /// 형광펜 펜촉.
    public static let highlighterTip = Color.yellow

    // MARK: 앱 에셋 색

    /// 시작 화면 바탕. 시작 화면 설정(Info.plist `UILaunchScreen`)이 같은 에셋을 읽어 앱 카탈로그에 둔다.
    public static let launchBackground = Color("LaunchBackground", bundle: .main)

    // MARK: 결산 장

    // 독서 끝 요약의 결산 장(SummaryView). 장 바탕(brand·ink·night·lifeGold)은 화면 모드와 상관없이 밝은 모드 값이고,
    // 그 위의 글자와 부품은 아래 색을 쓴다. 값은 시제품(`FlowPrototypeView` WrapStage) 그대로다.

    /// 울림 막대 다섯 색. [0]이 울림 1, [4]가 울림 5(인생문장).
    public static let wrapLevels: [Color] = [
        DSColorToken.wrapLevel1.color, DSColorToken.wrapLevel2.color, DSColorToken.wrapLevel3.color,
        DSColorToken.wrapLevel4.color, DSColorToken.wrapLevel5.color,
    ]
    /// 짙은 장(초록·먹색·검정) 위 글자, 진행 막대, 마치기 캡슐.
    public static let wrapOnDark = Color.white
    /// 인생문장 카드 그림자.
    public static let wrapShadow = Color.black.opacity(0.5)
}

// MARK: - 울림 장과 인생문장 순간 연출(SEO-284)

/// 울림 장(늘 어두운 색 모드)에만 쓰는 색. 장이 화면 모드와 상관없이 어두워서 값이 하나다.
/// 기준은 시제품(`FlowPrototypeView`)의 색이다. 같은 값의 토큰(어두운 모드 `brand`·`surface`·`separator`·`inkSecondary`)이
/// 있으면 그것을 쓰고, 없는 것만 여기 둔다.
extension DSColor {
    /// 아직 밝아지지 않은 문장 단어. 검은 바탕 위 흐린 회녹색.
    public static let nightDimInk = Color(red: 0x5A / 255, green: 0x61 / 255, blue: 0x5C / 255)
    /// 인생문장 단계에서 밝아진 문장 단어. 금빛이 도는 흰색.
    public static let lifeGoldInk = Color(red: 0xFF / 255, green: 0xF6 / 255, blue: 0xDA / 255)
    /// 인생문장 카드 뒷면. 아주 짙은 초록 검정.
    public static let lifeCardBack = Color(red: 0x17 / 255, green: 0x20 / 255, blue: 0x1B / 255)
    /// 흐르는 바탕(3×3 메시 그라디언트)의 점 색. 위 줄은 검정에 가깝고 아래로 갈수록 짙은 초록이 비친다.
    public static let nightFlow: [Color] = [
        nightFlowTop, nightFlowTop, nightFlowTop,
        Color(red: 0x12 / 255, green: 0x18 / 255, blue: 0x15 / 255),
        Color(red: 0x14 / 255, green: 0x20 / 255, blue: 0x1A / 255),
        Color(red: 0x12 / 255, green: 0x18 / 255, blue: 0x15 / 255),
        Color(red: 0x13 / 255, green: 0x24 / 255, blue: 0x1B / 255),
        Color(red: 0x18 / 255, green: 0x33 / 255, blue: 0x26 / 255),
        Color(red: 0x13 / 255, green: 0x24 / 255, blue: 0x1B / 255),
    ]
    private static let nightFlowTop = Color(red: 0x0F / 255, green: 0x12 / 255, blue: 0x10 / 255)
}
