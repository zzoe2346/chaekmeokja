import DesignSystem
import Testing

/// 묶음 행의 문장 사이 칸(나누기)과 앱이 넘기는 문구(`SelectRow.Copy`)를 `Parts` 값으로 본다(SEO-172).
@MainActor
@Suite
struct SelectRowCutTests {
    private let first = "오늘 읽은 한 쪽이 내일의 생각을 바꾼다."
    private let second = "천천히 읽어도 끝까지 가면 된다."
    private let third = "질문은 답보다 오래 남는다."

    @Test(
        "SEO-172 V13 문장 3개 묶음 → cuts 2개이고 첫 칸을 누르면 onCut(0), 둘째 칸은 onCut(1), onToggle 0번 / 문장 1개 → cuts 0개. 대조군: 문장 2개 → cuts 1개"
    )
    func cutPerGap() throws {
        var cuts: [Int] = []
        var toggles = 0
        let bundled = SelectRow(
            sentences: [first, second, third],
            isSelected: true,
            copy: Self.copy(bundleLabel: "3문장 묶음"),
            onToggle: { toggles += 1 },
            onCut: { cuts.append($0) }
        ).parts
        try #require(bundled.cuts.count == 2)
        bundled.cuts[0].perform()
        bundled.cuts[1].perform()
        #expect(cuts == [0, 1])
        #expect(toggles == 0)

        let single = SelectRow(
            sentences: [first], isSelected: true, copy: Self.copy(bundleLabel: nil), onToggle: {}
        ).parts
        #expect(single.cuts.isEmpty)

        // 대조군: 문장 2개는 칸 1개.
        let pair = SelectRow(
            sentences: [first, second], isSelected: true, copy: Self.copy(bundleLabel: "2문장 묶음"), onToggle: {}
        ).parts
        #expect(pair.cuts.count == 1)
    }

    @Test(
        "SEO-172 V14 copy.tag 추천인 한 문장 행 → 접근성 문구에 추천과 문장이 들어감 / 대조군: tag 없는 같은 행의 접근성 문구에는 추천이 없음"
    )
    func tagInAccessibilityText() {
        let tagged = SelectRow(
            sentences: [first], isSelected: false, copy: Self.copy(bundleLabel: nil, tag: "추천"), onToggle: {}
        ).parts.accessibilityText
        #expect(tagged.contains("추천"), "tag 있는 행 문구: \(tagged)")
        #expect(tagged.contains(first), "tag 있는 행 문구: \(tagged)")

        let staticTagged = SelectRow.accessibilityText(
            sentences: [first], isSelected: false, copy: Self.copy(bundleLabel: nil, tag: "추천"))
        #expect(staticTagged.contains("추천"), "accessibilityText 문구: \(staticTagged)")

        // 대조군: tag가 없으면 그 글자가 없다.
        let plain = SelectRow(
            sentences: [first], isSelected: false, copy: Self.copy(bundleLabel: nil), onToggle: {}
        ).parts.accessibilityText
        #expect(!plain.contains("추천"), "tag 없는 행 문구: \(plain)")
        #expect(plain.contains(first), "tag 없는 행 문구: \(plain)")
    }

    @Test(
        "SEO-172 V15 문장 3개 묶음에 cutActionTitles 빈 배열 → 접근성 동작 0개 / nil → 나누기 동작 2개 / 두 제목을 넘기면 그 제목 2개이고 둘째를 누르면 onCut(1)"
    )
    func cutAccessibilityActions() throws {
        let sentences = [first, second, third]

        let none = SelectRow(
            sentences: sentences, isSelected: true, copy: Self.copy(bundleLabel: "3문장 묶음", cutActionTitles: []),
            onToggle: {}
        ).parts
        #expect(none.accessibilityActions.isEmpty, "동작: \(none.accessibilityActions.map(\.title))")

        let fallback = SelectRow(
            sentences: sentences, isSelected: true, copy: Self.copy(bundleLabel: "3문장 묶음", cutActionTitles: nil),
            onToggle: {}
        ).parts
        #expect(fallback.accessibilityActions.map(\.title) == ["나누기", "나누기"])

        var cuts: [Int] = []
        let titled = SelectRow(
            sentences: sentences, isSelected: true,
            copy: Self.copy(bundleLabel: "3문장 묶음", cutActionTitles: ["1번째 문장 뒤에서 나누기", "2번째 문장 뒤에서 나누기"]),
            onToggle: {},
            onCut: { cuts.append($0) }
        ).parts
        #expect(titled.accessibilityActions.map(\.title) == ["1번째 문장 뒤에서 나누기", "2번째 문장 뒤에서 나누기"])
        try #require(titled.accessibilityActions.count == 2)
        titled.accessibilityActions[1].perform()
        #expect(cuts == [1])
    }

    private static func copy(
        bundleLabel: String?, cutActionTitles: [String]? = nil, tag: String? = nil
    ) -> SelectRow.Copy {
        SelectRow.Copy(
            selected: "선택됨",
            unselected: "선택 안 됨",
            bundleLabel: bundleLabel,
            split: "나누기",
            cutActionTitles: cutActionTitles,
            tag: tag
        )
    }
}
