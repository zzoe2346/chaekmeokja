import DesignSystem
import Foundation
import Testing

/// 상태 칩의 색 갈래(SEO-228).
@MainActor
@Suite
struct StatusChipToneTests {
    @Test(
        "SEO-228 V6 StatusChip(\"다 읽음\", tone: .muted) → 글자 inkSecondary, 면 surfaceSunken / (\"마치기만 남음\", tone: .warn) → warning, warningTint. 대조군: tone 없이 → .brand, brand·brandTint"
    )
    func mutedAndWarnParts() {
        let muted = StatusChip("다 읽음", tone: .muted)
        #expect(muted.tone == .muted)
        #expect(muted.parts.text == "다 읽음")
        #expect(muted.parts.foreground == .inkSecondary)
        #expect(muted.parts.background == .surfaceSunken)

        let warn = StatusChip("마치기만 남음", tone: .warn)
        #expect(warn.tone == .warn)
        #expect(warn.parts.text == "마치기만 남음")
        #expect(warn.parts.foreground == .warning)
        #expect(warn.parts.background == .warningTint)

        // 대조군: 지금까지의 칩은 그대로 brand.
        let plain = StatusChip("읽는 중")
        #expect(plain.tone == .brand)
        #expect(plain.parts.foreground == .brand)
        #expect(plain.parts.background == .brandTint)
    }

    @Test(
        "SEO-228 V6 StatusChip(\"읽는 중\").tone(.warn) → tone warn, 글자 그대로, 면 warningTint, 여백 8·4 그대로. .tone(.onBook) → onBook·onBookFill"
    )
    func toneModifier() {
        let warn = StatusChip("읽는 중").tone(.warn)
        #expect(warn.tone == .warn)
        #expect(warn.parts.text == "읽는 중")
        #expect(warn.parts.foreground == .warning)
        #expect(warn.parts.background == .warningTint)
        #expect(warn.parts.horizontalPadding == 8)
        #expect(warn.parts.verticalPadding == 4)

        let onBook = StatusChip("읽는 중", tone: .muted).tone(.onBook)
        #expect(onBook.tone == .onBook)
        #expect(onBook.parts.foreground == .onBook)
        #expect(onBook.parts.background == .onBookFill)
    }

    @Test("SEO-228 V6 컴포넌트 보기 StatusChip 묶음 → 칸 \"다 읽음\"과 \"마치기만 남음\"이 있다. 대조군: \"읽는 중\" 칸이 있다")
    func galleryCells() throws {
        let sections = ComponentGallery.sections
        let chip = try #require(
            sections.first { $0.component == "StatusChip" }, "StatusChip 칸 묶음이 없다: \(sections.map(\.component))")
        let titles = chip.cells.map(\.title)

        #expect(titles.contains("다 읽음"), "StatusChip 칸: \(titles)")
        #expect(titles.contains("마치기만 남음"), "StatusChip 칸: \(titles)")
        // 대조군
        #expect(titles.contains("읽는 중"), "StatusChip 칸: \(titles)")
    }
}
