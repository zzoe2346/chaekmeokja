import SwiftUI
import UIKit

/// 그림자 한 겹. `color`는 화면 모드로 풀리는 색이라 다크에서는 투명이다.
public struct DSShadowLayer: Sendable {
    public let color: UIColor
    public let radius: CGFloat
    public let x: CGFloat
    public let y: CGFloat
}

/// 그림자 여러 겹.
public struct DSShadowStyle: Sendable {
    public let layers: [DSShadowLayer]
}

/// 그림자 토큰. 기준은 캔버스 `sot.css`의 `--shadow-*`다(SEO-249). 다크에서는 그림자 없이 면 밝기로 나눈다.
public enum DSShadow {
    /// 카드·묶음 면. `0 1px 2px rgba(23,32,27,.06), 0 6px 18px rgba(23,32,27,.05)`.
    /// CSS 흐림 값은 SwiftUI `radius`의 두 배라 반으로 둔다.
    public static let card = DSShadowStyle(layers: [
        DSShadowLayer(color: lightOnly(alpha: 0.06), radius: 1, x: 0, y: 1),
        DSShadowLayer(color: lightOnly(alpha: 0.05), radius: 9, x: 0, y: 6),
    ])

    /// 홈 히어로의 큰 표지(`BookCover.Size.xl`). 책이 면 위에 떠 있게 깊고 넓게 깐다.
    /// `0 14px 30px rgba(10,30,30,.35)`(홈 시안 `Main.dc.html`).
    public static let cover = DSShadowStyle(layers: [
        DSShadowLayer(color: lightOnly(alpha: 0.35, red: 10, green: 30, blue: 30), radius: 15, x: 0, y: 14)
    ])

    /// 서재 책장 선반 위에 선 표지. `0 6px 12px rgba(40,30,20,.22)`(서재 시안 `Library.dc.html`).
    public static let shelfBook = DSShadowStyle(layers: [
        DSShadowLayer(color: lightOnly(alpha: 0.22, red: 40, green: 30, blue: 20), radius: 6, x: 0, y: 6)
    ])

    /// 라이트에서만 보이는 그림자 색. 캔버스 그림자 색은 라이트 ink(#17201B)다.
    private static func lightOnly(alpha: CGFloat, red: CGFloat = 23, green: CGFloat = 32, blue: CGFloat = 27)
        -> UIColor
    {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? .clear
                : UIColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
        }
    }
}

/// `style`의 겹을 차례로 그린다. 다크에서는 그리지 않아 화면 밖 렌더링을 하지 않는다.
/// `composite`면 라이트에서만 내용을 한 덩어리로 합친 뒤 그린다.
private struct DSShadowModifier: ViewModifier {
    let style: DSShadowStyle
    var composite = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if colorScheme == .dark {
            content
        } else {
            style.layers.reduce(composite ? AnyView(content.compositingGroup()) : AnyView(content)) { view, layer in
                AnyView(view.shadow(color: Color(uiColor: layer.color), radius: layer.radius, x: layer.x, y: layer.y))
            }
        }
    }
}

extension View {
    /// 카드·묶음 면 그림자(`DSShadow.card`). 라이트에서만 보인다.
    /// 카드를 한 덩어리로 합친 뒤 그린다. 합치지 않으면 안의 글자·칸마다 그림자를 따로 그려
    /// 스크롤이 무거워지고 글자에 그림자가 진다.
    public func dsCardShadow() -> some View {
        modifier(DSShadowModifier(style: DSShadow.card, composite: true))
    }

    /// 그림자 토큰 하나(`DSShadow.cover`, `.shelfBook` 등). 라이트에서만 보인다.
    /// 한 덩어리로 합친 뒤 그려 표지 안 글자에는 그림자가 지지 않는다.
    public func dsShadow(_ style: DSShadowStyle) -> some View {
        compositingGroup().modifier(DSShadowModifier(style: style))
    }

    /// `List`·`Form` 화면 바탕. 시스템 회색 대신 종이색(`DSColor.bg`)을 깔고, 묶음 면에 카드 그림자를 준다.
    /// 막대(탭·내비게이션) 뒤도 같은 바탕이 비치게 안전 영역 밖까지 깐다.
    /// `List`는 UIKit 목록이라 안의 줄마다 그림자가 지지 않는다. 합치면 목록 전체를 한 장으로 그리게 되어 합치지 않는다.
    public func dsListBackground() -> some View {
        scrollContentBackground(.hidden)
            .modifier(DSShadowModifier(style: DSShadow.card))
            .background(DSColor.bg.ignoresSafeArea())
    }
}
