import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝(S11) 제목 두 줄(SEO-232 V4).
@MainActor
@Suite
struct SessionSummaryTitleTests {
    @Test(
        "SEO-232 V4 남긴 문장 3개 → titleLeadText \"이번 독서에서\", titleText \"남긴 문장 3개\" / 1개 → \"이번 독서에서\", \"남긴 문장 1개\" / 0개 → titleLeadText nil, titleText \"이번 독서를 마쳤어요\""
    )
    func twoLineTitle() async {
        let three = await SummaryHarness.loaded(SummaryFixtures.summary(savedCount: 3))

        #expect(three.model.titleLeadText == "이번 독서에서")
        #expect(three.model.titleText == "남긴 문장 3개")

        let one = await SummaryHarness.loaded(SummaryFixtures.summary(savedCount: 1))

        #expect(one.model.titleLeadText == "이번 독서에서")
        #expect(one.model.titleText == "남긴 문장 1개")

        let none = await SummaryHarness.loaded(SummaryFixtures.summary(savedCount: 0))

        #expect(none.model.titleLeadText == nil)
        #expect(none.model.titleText == "이번 독서를 마쳤어요")
    }
}
