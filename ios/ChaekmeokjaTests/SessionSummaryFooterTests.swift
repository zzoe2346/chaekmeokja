import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝(S11) 요약이 뜰 때의 햅틱(SEO-232 V7).
@MainActor
@Suite
struct SessionSummaryFooterTests {
    @Test(
        "SEO-232 V7 요약을 받음 → successFeedbackCount 1, 다시 해 보기로 또 받아도 1 / 요약 500 → 0, 그 뒤 다시 해 보기 200 → 1. 대조군: 뜨기 전 0"
    )
    func successFeedbackOncePerSummary() async {
        let loaded = SummaryHarness()
        #expect(loaded.model.successFeedbackCount == 0)

        await loaded.model.onAppear()

        #expect(loaded.model.phase == .loaded)
        #expect(loaded.model.successFeedbackCount == 1)

        await loaded.model.retry()

        #expect(loaded.summaryAPI.calls == ["se_1", "se_1"])
        #expect(loaded.model.successFeedbackCount == 1)

        let failing = SummaryHarness(summary: [
            .failure(SummaryFixtures.serverError), .success(SummaryFixtures.summary()),
        ])
        await failing.model.onAppear()

        #expect(failing.model.phase == .failed)
        #expect(failing.model.successFeedbackCount == 0)

        await failing.model.retry()

        #expect(failing.model.phase == .loaded)
        #expect(failing.model.successFeedbackCount == 1)
    }
}
