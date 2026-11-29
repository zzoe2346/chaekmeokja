import DesignSystem
import SwiftUI
import Testing

/// 단계 슬라이더(SEO-207 울림). 단계 이름과 뜻은 부르는 쪽이 넘긴다.
@MainActor
@Suite
struct DSLevelSliderTests {
    private static let levels = [
        DSLevelSlider.Level(name: "스쳐 감", meaning: "읽고 지나감"),
        DSLevelSlider.Level(name: "머묾", meaning: "잠깐 멈춰 다시 읽음"),
        DSLevelSlider.Level(name: "스며듦", meaning: "생각이 조금 바뀜"),
        DSLevelSlider.Level(name: "새겨짐", meaning: "오래 기억하고 싶음"),
        DSLevelSlider.Level(name: "인생문장", meaning: "평생 가져갈 문장"),
    ]

    private static let copy = DSLevelSlider.Copy(unselected: "울림을 골라 주세요", accessibilityLabel: "울림")

    private static func parts(_ levels: [DSLevelSlider.Level], selection: Int?) -> DSLevelSlider.Parts {
        DSLevelSlider(levels: levels, selection: selection, copy: copy) { _ in }.parts
    }

    @Test(
        "SEO-207 V3 DSLevelSlider 안 고름 → 제목 unselected, 뜻 없음, 눈금 5개, 채움 0, 손잡이 없음. 대조군: 3 → 스며듦·생각이 조금 바뀜, 채움 3, 손잡이 / 1 → 스쳐 감 / 5 → 인생문장 / 단계 3개면 눈금 3개"
    )
    func partsShowLevelNameAndMeaning() {
        let none = Self.parts(Self.levels, selection: nil)
        #expect(none.title == "울림을 골라 주세요")
        #expect(none.meaning == nil)
        #expect(none.tickCount == 5)
        #expect(none.filledTickCount == 0)
        #expect(!none.showsThumb)

        let middle = Self.parts(Self.levels, selection: 3)
        #expect(middle.title == "스며듦")
        #expect(middle.meaning == "생각이 조금 바뀜")
        #expect(middle.tickCount == 5)
        #expect(middle.filledTickCount == 3)
        #expect(middle.showsThumb)

        let first = Self.parts(Self.levels, selection: 1)
        #expect(first.title == "스쳐 감")
        #expect(first.meaning == "읽고 지나감")
        #expect(first.filledTickCount == 1)
        #expect(first.showsThumb)

        let last = Self.parts(Self.levels, selection: 5)
        #expect(last.title == "인생문장")
        #expect(last.meaning == "평생 가져갈 문장")
        #expect(last.filledTickCount == 5)

        // 대조군: 눈금 수는 넘긴 단계 수를 따른다.
        let three = Self.parts(Array(Self.levels.prefix(3)), selection: 2)
        #expect(three.tickCount == 3)
        #expect(three.title == "머묾")
        #expect(three.meaning == "잠깐 멈춰 다시 읽음")
    }

    @Test(
        "SEO-207 V4 DSLevelSlider.level(at:) 너비 400, 단계 5 → x 0은 1, 110은 2, 200은 3, 290은 4, 400은 5, 막대 밖 -20은 1, 450은 5. 대조군: 너비 300, 단계 3 → 0은 1, 150은 2, 300은 3"
    )
    func levelAtNearestTick() {
        #expect(DSLevelSlider.level(at: 0, width: 400, count: 5) == 1)
        #expect(DSLevelSlider.level(at: 110, width: 400, count: 5) == 2)
        #expect(DSLevelSlider.level(at: 200, width: 400, count: 5) == 3)
        #expect(DSLevelSlider.level(at: 290, width: 400, count: 5) == 4)
        #expect(DSLevelSlider.level(at: 400, width: 400, count: 5) == 5)
        #expect(DSLevelSlider.level(at: -20, width: 400, count: 5) == 1)
        #expect(DSLevelSlider.level(at: 450, width: 400, count: 5) == 5)

        #expect(DSLevelSlider.level(at: 0, width: 300, count: 3) == 1)
        #expect(DSLevelSlider.level(at: 150, width: 300, count: 3) == 2)
        #expect(DSLevelSlider.level(at: 300, width: 300, count: 3) == 3)
    }
}
