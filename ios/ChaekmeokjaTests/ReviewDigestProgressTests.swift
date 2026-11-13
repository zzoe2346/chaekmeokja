import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewDigestProgressTests {
    @Test(
        "REV-01 V4 사진 3장 중 2장 소화(ready, low_ocr, processing) → digestProgress (done 2, total 3), ProgressBanner(done: 2, total: 3) 글자 == progressText == \"3장 중 2장\" / 셋 다 ready → digestProgress nil, progressText nil"
    )
    func digestProgressMatchesBanner() async throws {
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo("ph_2", shotOrder: 2, status: .lowOcr),
                        ReviewFixtures.photo("ph_3", shotOrder: 3, status: .processing),
                    ],
                    pollAfterMs: 2000
                )))

        await harness.model.onAppear()

        try #require(harness.model.loadState == .loaded)
        #expect(harness.model.digestProgress == ReviewDigestProgress(done: 2, total: 3))
        #expect(ProgressBanner(done: 2, total: 3).parts.countText == "3장 중 2장")
        #expect(harness.model.progressText == "3장 중 2장")

        // 셋 다 소화했으면 띠가 없다.
        let finished = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo(
                            "ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo(
                            "ph_3", shotOrder: 3, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ],
                    pollAfterMs: nil
                )))

        await finished.model.onAppear()

        try #require(finished.model.loadState == .loaded)
        #expect(finished.model.digestProgress == nil)
        #expect(finished.model.progressText == nil)
    }
}
