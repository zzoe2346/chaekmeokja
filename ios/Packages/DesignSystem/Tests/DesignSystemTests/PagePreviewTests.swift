import DesignSystem
import SwiftUI
import Testing

/// 되짚어 보기의 큰 페이지 미리보기(SEO-229).
@MainActor
@Suite
struct PagePreviewTests {
    @Test(
        "SEO-229 V15 PagePreview(.blurred) → 흐림 0보다 큼, 모서리 DSRadius.md, 누르면 onTap 1번, 누를 곳 이름은 넘긴 문구. 대조군: 기본(.plain) → 흐림 0"
    )
    func blurredAndPlain() {
        var taps = 0
        let blurred = PagePreview(
            style: .blurred,
            accessibilityLabel: "원본 보기",
            onTap: { taps += 1 },
            content: { Color.gray }
        ).parts

        #expect(blurred.blurRadius > 0)
        #expect(blurred.cornerRadius == DSRadius.md)
        #expect(blurred.tap.title == "원본 보기")

        blurred.tap.perform()

        #expect(taps == 1)

        // 대조군: 기본 모양
        let plain = PagePreview(accessibilityLabel: "원본 보기", onTap: {}, content: { Color.gray }).parts

        #expect(plain.blurRadius == 0)
        #expect(plain.cornerRadius == DSRadius.md)
        #expect(plain.tap.title == "원본 보기")
    }
}
