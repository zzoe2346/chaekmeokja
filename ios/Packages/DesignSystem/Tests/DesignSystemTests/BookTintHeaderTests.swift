import DesignSystem
import Foundation
import Testing

/// 책 상세 머리 `BookTintHeader`(SEO-228).
@MainActor
@Suite
struct BookTintHeaderTests {
    @Test(
        "SEO-228 V5 BookTintHeader(paletteIndex 3, 칩 \"읽는 중\").parts → 색 번호 3, 모서리 24(xl), 안쪽 20(s5), 제목 onBook, 저자 onBookSecondary. 칩은 tone onBook, 면 onBookFill, 글자 그대로"
    )
    func parts() {
        let header = BookTintHeader(
            title: "데미안", author: "헤르만 헤세", paletteIndex: 3, status: StatusChip("읽는 중"))
        let parts = header.parts

        #expect(parts.paletteIndex == 3)
        #expect(parts.cornerRadius == 24)
        #expect(parts.cornerRadius == DSRadius.xl)
        #expect(parts.padding == 20)
        #expect(parts.padding == DSSpacing.s5)
        #expect(parts.titleColor == .onBook)
        #expect(parts.authorColor == .onBookSecondary)

        let chip = header.statusChip
        #expect(chip.tone == .onBook)
        #expect(chip.parts.text == "읽는 중")
        #expect(chip.parts.foreground == .onBook)
        #expect(chip.parts.background == .onBookFill)
    }

    @Test(
        "SEO-228 V5 BookTintHeader에 muted 칩 \"다 읽음\", paletteIndex 0, 저자 nil을 넘기면 → 칩도 onBook·onBookFill로 바뀌고 글자 \"다 읽음\", 색 번호 0. 대조군: 넘긴 칩 자체는 muted"
    )
    func passedChipBecomesOnBook() {
        let passed = StatusChip("다 읽음", tone: .muted)
        let header = BookTintHeader(title: "데미안", author: nil, paletteIndex: 0, status: passed)

        #expect(header.parts.paletteIndex == 0)
        #expect(header.statusChip.tone == .onBook)
        #expect(header.statusChip.parts.text == "다 읽음")
        #expect(header.statusChip.parts.background == .onBookFill)
        // 대조군: 머리가 바꾼 것이지 칩이 처음부터 onBook인 것이 아니다.
        #expect(passed.parts.background == .surfaceSunken)
    }

    @Test(
        "SEO-228 V5 색 토큰 on-book·on-book-secondary·on-book-fill이 rawValue로 읽힌다. 컴포넌트 보기에 BookTintHeader 묶음(파일 BookTintHeader)과 칸 1개 이상"
    )
    func tokensAndGallery() throws {
        #expect(DSColorToken(rawValue: "on-book") == .onBook)
        #expect(DSColorToken(rawValue: "on-book-secondary") == .onBookSecondary)
        #expect(DSColorToken(rawValue: "on-book-fill") == .onBookFill)
        _ = [DSColor.onBook, DSColor.onBookSecondary, DSColor.onBookFill]

        let sections = ComponentGallery.sections
        let section = try #require(
            sections.first { $0.component == "BookTintHeader" },
            "BookTintHeader 칸 묶음이 없다: \(sections.map(\.component))")
        #expect(section.file == "BookTintHeader")
        #expect(!section.cells.isEmpty, "BookTintHeader 칸이 비었다")
    }
}
