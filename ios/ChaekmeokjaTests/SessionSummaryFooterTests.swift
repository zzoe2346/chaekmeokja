import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝(S11) 책 칩 색, 해보기 칸, 주 버튼, 요약이 뜰 때의 햅틱(SEO-232 V7).
@MainActor
@Suite
struct SessionSummaryFooterTests {
    @Test(
        "SEO-232 V7 세션 bk_7 → bookPaletteIndex == index(for: bk_7) / 세션 조회 오프라인 → nil. 대조군: 세션 bk_9 → index(for: bk_9)"
    )
    func bookChipUsesSessionBookColor() async {
        let harness = SummaryHarness()
        #expect(harness.model.bookPaletteIndex == nil)

        await harness.model.onAppear()

        #expect(harness.model.bookPaletteIndex == BookCoverPalette.index(for: "bk_7"))

        let noSession = SummaryHarness(session: [.failure(SummaryFixtures.offline)])
        await noSession.model.onAppear()

        #expect(noSession.model.phase == .loaded)
        #expect(noSession.model.bookPaletteIndex == nil)

        // 대조군: 다른 책의 세션이면 그 책 색. 두 책의 색 번호는 다르다.
        #expect(BookCoverPalette.index(for: "bk_7") != BookCoverPalette.index(for: "bk_9"))
        let other = SummaryHarness(
            session: [.success(SummaryFixtures.session(bookId: "bk_9"))],
            book: [.success(SummaryFixtures.book(id: "bk_9"))]
        )
        await other.model.onAppear()

        #expect(other.model.bookPaletteIndex == BookCoverPalette.index(for: "bk_9"))
    }

    @Test(
        "SEO-232 V7 저장한 해보기 2개 → actionCountText \"해보기 2개\", 주 버튼 confirmTitle \"마치기\". 대조군: 해보기 1개 → \"해보기 1개\""
    )
    func actionsAndConfirmCopy() async {
        let two = await SummaryHarness.loaded(
            SummaryFixtures.summary(actions: [SummaryFixtures.savedAction(1), SummaryFixtures.savedAction(2)]))

        #expect(two.model.actionCountText == "해보기 2개")
        #expect(SummaryModel.confirmTitle == "마치기")

        let one = await SummaryHarness.loaded(SummaryFixtures.summary(actions: [SummaryFixtures.savedAction(1)]))

        #expect(one.model.actionCountText == "해보기 1개")
    }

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
