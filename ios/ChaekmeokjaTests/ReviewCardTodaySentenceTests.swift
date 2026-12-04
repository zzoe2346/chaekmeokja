import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 오늘의 문장(복습 카드 S16)의 감상 칸, 해보기 칸, 지운 문장 문구(SEO-233).
@Suite
@MainActor
struct ReviewCardTodaySentenceTests {
    private typealias Fixtures = ReviewCardFixtures

    /// 고정 시계보다 3일 앞에 먹은 문장 `hl_1`. 감상과 해보기만 고른다.
    private static func detail(feeling: HighlightFeeling?, actions: [HighlightAction] = []) -> HighlightDetail {
        HighlightDetail(
            id: "hl_1",
            text: "작은 습관이 큰 차이를 만든다",
            page: 132,
            savedAt: Fixtures.date("2026-11-05T10:00:00+09:00"),
            book: Fixtures.book,
            photoId: "ph_1",
            actions: actions,
            feeling: feeling
        )
    }

    private static func feeling(rating: Int?, emotions: [FeelingEmotion], memo: String) -> HighlightFeeling {
        HighlightFeeling(
            rating: rating, emotions: emotions, memo: memo, updatedAt: Fixtures.date("2026-11-06T09:00:00+09:00"))
    }

    private static func harness(_ detail: HighlightDetail) -> ReviewCardHarness {
        ReviewCardHarness(api: ReviewCardDetailAPI(detail: [.success(detail)]))
    }

    @Test(
        "SEO-233 V2 감상(울림 4, 위로·결심, 한 줄 감상) 있는 문장 → feelingSummary 새겨짐·오래 기억하고 싶음·감정 없음·한 줄 감상, 머리 \"그때 남긴 감상\", 버튼 \"고치기\" / 누름 → path [문장 상세 hl_1]"
    )
    func showsFeelingSummaryAndOpensDetail() async throws {
        let harness = Self.harness(
            Self.detail(feeling: Self.feeling(rating: 4, emotions: [.comfort, .resolve], memo: "회의 전에 다시 읽을 것")))

        await harness.model.load()

        let model = harness.model
        try #require(model.phase == .loaded)
        let summary = try #require(model.feelingSummary)
        #expect(summary.levelName == "새겨짐")
        #expect(summary.levelMeaning == "오래 기억하고 싶음")
        // 감정은 보이지 않는다(감정 태그를 뺌).
        #expect(summary.emotions.isEmpty)
        #expect(summary.memo == "회의 전에 다시 읽을 것")
        #expect(model.feelingHeader == "그때 남긴 감상")
        #expect(model.feelingButtonTitle == "고치기")
        #expect(model.path.isEmpty)

        model.editFeeling()

        #expect(model.path == [.highlight("hl_1")])
        #expect(harness.closes.closeCount == 0)
    }

    @Test(
        "SEO-233 V2 감상 nil → feelingSummary nil, 머리 없음, 버튼 \"감상 남기기\", 누름 → path [문장 상세 hl_1] / 세 칸 다 빈 감상 → 감상 nil과 같음"
    )
    func emptyFeelingShowsLeaveButton() async throws {
        let cases: [(String, HighlightFeeling?)] = [
            ("감상 nil", nil),
            ("세 칸 빈 감상", Self.feeling(rating: nil, emotions: [], memo: "")),
        ]
        for (name, feeling) in cases {
            let harness = Self.harness(Self.detail(feeling: feeling))

            await harness.model.load()

            let model = harness.model
            try #require(model.phase == .loaded, "\(name)")
            #expect(model.feelingSummary == nil, "\(name)")
            #expect(model.feelingHeader == nil, "\(name)")
            #expect(model.feelingButtonTitle == "감상 남기기", "\(name)")
            #expect(model.path.isEmpty, "\(name)")

            model.editFeeling()

            #expect(model.path == [.highlight("hl_1")], "\(name)")
        }
    }

    @Test(
        "SEO-233 V3 해보기 둘(해볼 것, 해본 것) 있는 문장 → 칸 제목 \"이 문장에서 나온 해보기\"(문장 상세와 같은 키), 해보기 줄 둘 / 해본 것 누름 → path [해보기 상세 ac_2]. 대조군: 해보기 없음 → 줄 없음"
    )
    func showsActionsAndOpensActionDetail() async throws {
        let actions = [
            HighlightAction(id: "ac_1", content: "회의 전에 문장 다시 읽기", status: "todo"),
            HighlightAction(id: "ac_2", content: "하루 한 쪽 읽기", status: "done"),
        ]
        let harness = Self.harness(Self.detail(feeling: nil, actions: actions))

        await harness.model.load()

        let model = harness.model
        try #require(model.phase == .loaded)
        #expect(model.actionsTitle == "이 문장에서 나온 해보기")
        #expect(model.actionsTitle == String(localized: .highlightSectionActions))
        #expect(model.actions.map(\.id) == ["ac_1", "ac_2"])
        #expect(model.actions.map(\.content) == ["회의 전에 문장 다시 읽기", "하루 한 쪽 읽기"])
        #expect(model.actions.map(\.isDone) == [false, true])
        #expect(model.path.isEmpty)

        model.selectAction(id: "ac_2")

        #expect(model.path == [.action("ac_2")])
        #expect(harness.closes.closeCount == 0)

        // 대조군: 해보기 없는 문장 → 줄 없음
        let none = Self.harness(Self.detail(feeling: nil, actions: []))

        await none.model.load()

        try #require(none.model.phase == .loaded)
        #expect(none.model.actions.isEmpty)
    }

    @Test("SEO-233 V4 상세 404 → \"지운 문장이에요\", 감상·해보기 없음. 대조군: 200 → 상태 문구 없음")
    func deletedSentenceMessage() async throws {
        let deleted = ReviewCardHarness(api: ReviewCardDetailAPI(detail: [.failure(Fixtures.notFound)]))

        await deleted.model.load()

        #expect(deleted.model.phase == .deleted)
        #expect(deleted.model.statusMessage == "지운 문장이에요")
        #expect(deleted.model.feelingSummary == nil)
        #expect(deleted.model.actions.isEmpty)

        // 대조군: 200 → 문구 없음
        let loaded = Self.harness(
            Self.detail(
                feeling: Self.feeling(rating: 4, emotions: [.comfort], memo: ""),
                actions: [HighlightAction(id: "ac_1", content: "회의 전에 문장 다시 읽기", status: "todo")]))

        await loaded.model.load()

        #expect(loaded.model.phase == .loaded)
        #expect(loaded.model.statusMessage == nil)
        #expect(loaded.model.feelingSummary != nil)
        #expect(loaded.model.actions.map(\.id) == ["ac_1"])
    }
}
