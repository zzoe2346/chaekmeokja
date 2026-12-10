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
    /// 책 색 면(`BookTintHeader`) 위 글자. 책 색은 모든 변형에서 흰 글자와 4.5:1 이상이라 화면 모드와 상관없이 같다.
    case onBook = "on-book"
    /// 책 색 면 위 흐린 글자(저자).
    case onBookSecondary = "on-book-secondary"
    /// 책 색 면 위 칩 바탕.
    case onBookFill = "on-book-fill"
    /// 서재 책장 선반 면. 따뜻한 나무색.
    case shelf
    /// 선반 아래 두께(한 단계 진한 면).
    case shelfEdge = "shelf-edge"

    /// 화면 모드와 대비 설정에 따라 바뀌는 색. 값은 패키지 에셋(`Colors.xcassets`)에 라이트·다크·대비 증가로 두고,
    /// 기준은 캔버스 `sot.css`의 `:root`·`.t-dark`다(SEO-249). 대비 증가 값은 캔버스에 없어 앱이 정했다.
    public var uiColor: UIColor {
        switch self {
        case .onBook: .white
        case .onBookSecondary: .white.withAlphaComponent(0.82)
        case .onBookFill: .white.withAlphaComponent(0.14)
        default: assetColor
        }
    }

    private var assetColor: UIColor {
        let base = UIColor(named: assetName, in: .module, compatibleWith: nil) ?? .label
        #if DEBUG
            guard Self.neutralTokens.contains(self) else { return base }
            return UIColor { traits in
                let resolved = base.resolvedColor(with: traits)
                guard DSColorStage.current.neutralizesGrays, traits.userInterfaceStyle != .dark else { return resolved }
                var color = OKLCH(resolved)
                // 흰색처럼 이미 색이 없는 값은 그대로 둔다.
                guard color.c > 0.002 else { return resolved }
                color.c = 0.004
                color.h = 75
                return color.uiColor
            }
        #else
            return base
        #endif
    }

    #if DEBUG
        /// 칙칙함 빼기 2단계에서 초록·노랑기를 빼는 회색 토큰.
        private static let neutralTokens: Set<DSColorToken> = [
            .bg, .surface, .surfaceSunken, .separator, .ink, .inkSecondary, .inkTertiary, .controlOff,
        ]
    #endif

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
    public static let onBook = DSColorToken.onBook.color
    public static let onBookSecondary = DSColorToken.onBookSecondary.color
    public static let onBookFill = DSColorToken.onBookFill.color
    public static let shelf = DSColorToken.shelf.color
    public static let shelfEdge = DSColorToken.shelfEdge.color
    /// 큰 표지 왼쪽 책등 그늘. 표지 색 위에 겹치는 반투명 검정이라 화면 모드와 상관없이 같다.
    public static let coverSpine = Color.black.opacity(0.16)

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

    // MARK: 가이드 그림의 형광펜

    /// 형광펜으로 칠한 자리.
    public static let highlighter = Color.yellow.opacity(0.55)
    /// 형광펜 펜촉.
    public static let highlighterTip = Color.yellow

    // MARK: 문장 탭 한 장씩 보기의 하트

    /// 하트(좋아요)와 그 수. 책 색 바탕(밝은 면) 위에 놓여 모드와 상관없이 같은 색이다.
    public static let heart = Color(red: 0.93, green: 0.27, blue: 0.43)

    // MARK: 앱 에셋 색

    /// 시작 화면 바탕. 시작 화면 설정(Info.plist `UILaunchScreen`)이 같은 에셋을 읽어 앱 카탈로그에 둔다.
    public static let launchBackground = Color("LaunchBackground", bundle: .main)

    // MARK: 결산

    /// 한 장 결산(SummaryView)의 검은 머리 위 글자. 결산은 밝은 모드로 고정이라 늘 흰색이다.
    public static let wrapOnDark = Color.white
}
