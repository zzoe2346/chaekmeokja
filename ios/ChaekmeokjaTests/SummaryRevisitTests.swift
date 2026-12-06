import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세의 독서 기록 줄을 누르면 그 독서의 결산을 다시 본다. 다시 보기는 알림을 묻지 않고, 아래 버튼은 "닫기"다.
@MainActor
@Suite
struct SummaryRevisitTests {
    private typealias Fixtures = BookDetailFixtures

    @Test(
        "BOOK-SUMMARY V1 독서 기록 ses_1 줄을 누름 → summaryTarget ses_1, 다시 눌러도(ses_2) 그대로 ses_1, 닫기 → nil. 대조군: 누르기 전에는 nil"
    )
    func sessionRowOpensSummary() async throws {
        let sessions = [
            Fixtures.session(
                "ses_1", startedAt: Fixtures.date("2026-11-07T03:00:00Z"), readSeconds: 2520, highlightCount: 4),
            Fixtures.session(
                "ses_2", startedAt: Fixtures.date("2026-11-01T03:00:00Z"), readSeconds: 30, highlightCount: 1),
        ]
        let harness = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(sessions: sessions, sessionTotal: 2))))
        await harness.model.onAppear()
        try #require(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2"])

        // 대조군
        #expect(harness.model.summaryTarget == nil)

        harness.model.openSummary(sessionId: "ses_1")
        #expect(harness.model.summaryTarget?.id == "ses_1")

        harness.model.openSummary(sessionId: "ses_2")
        #expect(harness.model.summaryTarget?.id == "ses_1")

        harness.model.closeSummary()
        #expect(harness.model.summaryTarget == nil)
    }

    @Test(
        "BOOK-SUMMARY V2 다시 보기, 요약이 알림 묻기 → 알림 묻기 없음, me 조회 없음, 버튼 \"닫기\", 닫기 → 끝 시트 없이 바로 닫힘(onClose nil 한 번). 대조군: 독서 직후 → 알림 묻기, 버튼 \"마치기\", 닫기 → 끝 시트"
    )
    func revisitSkipsNotifyAsk() async throws {
        let summary = SummaryFeelingFixtures.summary(savedCount: 2, askNotification: true)
        let revisit = await SummaryFeelingHarness.appeared(summary: summary, isRevisit: true)

        #expect(revisit.model.phase == .loaded)
        #expect(revisit.model.isNotifyAskPresented == false)
        #expect(revisit.meAPI.callCount == 0)
        #expect(revisit.model.confirmButtonTitle == "닫기")

        revisit.model.confirm()

        #expect(revisit.model.endStep == nil)
        #expect(revisit.closes.notices == [nil])

        // 대조군: 독서 직후
        let fresh = await SummaryFeelingHarness.appeared(summary: summary)

        #expect(fresh.model.isNotifyAskPresented)
        #expect(fresh.model.confirmButtonTitle == "마치기")
        fresh.model.confirm()
        #expect(fresh.model.endStep == .notify)
        #expect(fresh.closes.notices.isEmpty)
    }
}
