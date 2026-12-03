import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 방금 남긴 문장(SEO-208) 중 상세를 못 받은 문장은 뺀다. 이미 있는 감상에서 시작하는 것은 울림 장(SEO-275, `FeelingStepExistingTests`)이 본다.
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
        "SEO-208 V17 고른 문장 중 상세 GET이 404인 hl_9 → 방금 남긴 문장에서 빠지고 hl_2만, PUT 0번. 대조군: 둘 다 받으면 hl_2·hl_3"
    )
    func dropsSentenceWithoutDetail() async throws {
        let missing = Highlight(
            id: "hl_9", text: "지워진 문장", page: nil, savedAt: Fixtures.date("2026-11-27T10:30:00Z"), book: Fixtures.book)
        let server = Fixtures.server()
        let (model, _) = await Self.appeared(
            savedCount: 2, firstPage: Fixtures.page([missing, Fixtures.hl2]), server: server)

        #expect(model.feelingItems.map(\.id) == ["hl_2"])
        #expect(model.recentSentences.map(\.id) == ["hl_2"])
        model.confirm()
        #expect(server.callCount(.feeling) == 0)

        let (both, _) = await Self.appeared(
            savedCount: 2, firstPage: Fixtures.page([Fixtures.hl3, Fixtures.hl2]), server: Fixtures.server())

        #expect(both.feelingItems.map(\.id) == ["hl_2", "hl_3"])
    }
}
