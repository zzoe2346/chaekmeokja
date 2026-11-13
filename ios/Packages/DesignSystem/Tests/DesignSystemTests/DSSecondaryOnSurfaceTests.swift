import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 흰 카드 위 보조 버튼: 틴트가 surface-sunken이고 누를 크기를 지킨다.
@MainActor
@Suite
struct DSSecondaryOnSurfaceTests {
    @Test(
        "IOS-25 V11 secondaryTint(onSurface: true) → surfaceSunken, false → surface / \"다시 찍기\" dsSecondary(onSurface: true) 너비·높이 44pt 이상"
    )
    func secondaryOnSurface() {
        #expect(DSButtonKind.secondaryTint(onSurface: true) == .surfaceSunken)
        #expect(DSButtonKind.secondaryTint(onSurface: false) == .surface)

        let size = measure(Button("다시 찍기") {}.dsSecondary(onSurface: true))
        #expect(size.width >= 44, "너비 \(size.width)")
        #expect(size.height >= 44, "높이 \(size.height)")
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
