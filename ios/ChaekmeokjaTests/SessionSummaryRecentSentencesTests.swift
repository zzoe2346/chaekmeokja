import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝(S11) "방금 남긴 문장" 칸(SEO-232 V6). 감상 시트용으로 받은 문장을 그대로 보인다.
@MainActor
@Suite
struct SessionSummaryRecentSentencesTests {
    @Test(
        "SEO-232 V6 문장 2개를 남긴 독서, 이 책 문장 목록 최신순 hl_3·hl_2·hl_1 → recentSentences hl_2·hl_3(저장 순), 감상 문장과 같음, showsRecentSentences true, 제목 \"방금 남긴 문장\""
    )
    func showsJustSavedSentences() async {
        let harness = await SummaryFeelingHarness.appeared(summary: SummaryFeelingFixtures.summary(savedCount: 2))

        #expect(harness.model.recentSentences.map(\.id) == ["hl_2", "hl_3"])
        #expect(
            harness.model.recentSentences.map(\.text) == ["작은 습관이 큰 차이를 만든다", "새는 알에서 나오려고 투쟁한다"])
        #expect(harness.model.recentSentences == harness.model.feelingItems)
        #expect(harness.model.showsRecentSentences == true)
        #expect(SummaryModel.recentSentencesTitle == "방금 남긴 문장")
    }

    @Test(
        "SEO-232 V6 이 책 문장 목록 조회 500 → recentSentences 비어 있음, showsRecentSentences false / 남긴 문장 0개 → 비어 있음, false. 대조군: 목록을 받으면 1개, true"
    )
    func hidesWhenSentencesMissing() async {
        let failed = await SummaryFeelingHarness.appeared(
            summary: SummaryFeelingFixtures.summary(savedCount: 2),
            firstPage: .failure(SummaryFeelingFixtures.serverError)
        )

        #expect(failed.model.phase == .loaded)
        #expect(failed.model.recentSentences.isEmpty)
        #expect(failed.model.showsRecentSentences == false)

        let none = await SummaryFeelingHarness.appeared(summary: SummaryFeelingFixtures.summary(savedCount: 0))

        #expect(none.model.recentSentences.isEmpty)
        #expect(none.model.showsRecentSentences == false)

        // 대조군
        let one = await SummaryFeelingHarness.appeared(summary: SummaryFeelingFixtures.summary(savedCount: 1))

        #expect(one.model.recentSentences.map(\.id) == ["hl_3"])
        #expect(one.model.showsRecentSentences == true)
    }
}
