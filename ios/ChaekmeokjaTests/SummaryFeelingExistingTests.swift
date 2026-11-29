import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 감상 단계(SEO-208)가 고른 문장에 이미 감상이 있을 때: 덮어쓰지 않고 그 감상에서 시작한다. 상세를 못 받은 문장은 뺀다.
@MainActor
@Suite
struct SummaryFeelingExistingTests {
    private typealias Fixtures = SummaryFeelingFixtures

    /// 정한 서버와 문장 목록 첫 쪽으로 `SummaryModel`을 만들고 `onAppear()`까지 기다린다.
    private static func appeared(
        savedCount: Int, firstPage: HighlightPage, server: FeelingFakeHighlightServer
    ) async -> (model: SummaryModel, closes: ActionCloseRecorder) {
        let log = SummaryCallLog()
        let closes = ActionCloseRecorder()
        let store = DataStore(
            highlightsAPI: SummaryFeelingFakeHighlightsAPI(log: log, first: .success(firstPage)),
            highlightDetailAPI: server,
            bookDetailAPI: SummaryFakeBookDetailAPI(log: log, [.success(SummaryFixtures.book())]),
            highlightFeelingAPI: server
        )
        let model = SummaryModel(
            sessionId: SummaryFixtures.sessionId,
            summaryAPI: SummaryFakeSummaryAPI(log: log, [.success(Fixtures.summary(savedCount: savedCount))]),
            sessionAPI: SummaryFakeSessionAPI(log: log, [.success(SummaryFixtures.session())]),
            store: store,
            onClose: { notice in closes.record(notice) },
            config: { Fixtures.config(feelingMemoMaxLength: 500) }
        )
        await model.onAppear()
        return (model, closes)
    }

    @Test(
        "SEO-208 V16 고른 문장 hl_2에 이미 울림 5·한 줄 감상이 있으면 → 감상 칸이 그 값에서 시작, 감정 하나 고르면 PUT(5, [awe], 전에 쓴 글). 대조군: 감상 없는 hl_3은 빈 칸"
    )
    func startsFromExistingFeeling() async throws {
        let existing = FeelingFixtures.feeling(rating: 5, emotions: [], memo: "전에 쓴 글")
        let server = FeelingFakeHighlightServer(
            FeelingFixtures.detail(id: Fixtures.hl2.id, text: Fixtures.hl2.text, feeling: existing),
            FeelingFixtures.detail(id: Fixtures.hl3.id, text: Fixtures.hl3.text)
        )
        let (model, closes) = await Self.appeared(
            savedCount: 2, firstPage: Fixtures.page([Fixtures.hl3, Fixtures.hl2]), server: server)

        model.confirm()

        let first = try #require(model.currentFeelingEditor)
        #expect(first.highlightId == "hl_2")
        #expect(first.value == FeelingEditor.Value(rating: 5, emotions: [], memo: "전에 쓴 글"))

        await first.toggleEmotion(.awe)

        #expect(server.feelingCalls == [FeelingCall(id: "hl_2", rating: 5, emotions: [.awe], memo: "전에 쓴 글")])

        await model.nextFeeling()

        let second = try #require(model.currentFeelingEditor)
        #expect(second.highlightId == "hl_3")
        #expect(second.value == FeelingEditor.Value(rating: nil, emotions: [], memo: ""))
        #expect(closes.notices.isEmpty)
    }

    @Test(
        "SEO-208 V17 고른 문장 중 상세 GET이 404인 hl_9 → 감상 단계에서 빠지고 hl_2만, PUT 0번. 대조군: 둘 다 받으면 hl_2·hl_3"
    )
    func dropsSentenceWithoutDetail() async throws {
        let missing = Highlight(
            id: "hl_9", text: "지워진 문장", page: nil, savedAt: Fixtures.date("2026-11-27T10:30:00Z"), book: Fixtures.book)
        let (model, _) = await Self.appeared(
            savedCount: 2, firstPage: Fixtures.page([missing, Fixtures.hl2]), server: Fixtures.server())

        #expect(model.feelingItems.map(\.id) == ["hl_2"])
        model.confirm()
        #expect(model.endStepCount == 1)
        #expect(model.currentFeelingEditor?.highlightId == "hl_2")

        let (both, _) = await Self.appeared(
            savedCount: 2, firstPage: Fixtures.page([Fixtures.hl3, Fixtures.hl2]), server: Fixtures.server())

        #expect(both.feelingItems.map(\.id) == ["hl_2", "hl_3"])
    }
}
