import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝(S11) 숫자 세 칸(`StatLine`, SEO-232 V5).
@MainActor
@Suite
struct SessionSummaryStatsTests {
    @Test(
        "SEO-232 V5 요약 3480초·사진 4장·문장 3개 → stats 세 칸 차례로 (\"58분\", \"읽은 시간\"), (\"4장\", \"찍은 사진\"), (\"3개\", \"남긴 문장\"). 대조군: 60초·0장·0개 → (\"1분\"), (\"0장\"), (\"0개\")"
    )
    func statsInOrder() async {
        let harness = await SummaryHarness.loaded(
            SummaryFixtures.summary(readSeconds: 3480, photoCount: 4, savedCount: 3))

        #expect(
            harness.model.stats == [
                StatLine.Item(value: "58분", label: "읽은 시간"),
                StatLine.Item(value: "4장", label: "찍은 사진"),
                StatLine.Item(value: "3개", label: "남긴 문장"),
            ])
        #expect(harness.model.photoCountText == "4장")
        #expect(harness.model.savedCountText == "3개")

        // 대조군: 값은 요약을 따른다.
        let empty = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 60, photoCount: 0, savedCount: 0))

        #expect(
            empty.model.stats == [
                StatLine.Item(value: "1분", label: "읽은 시간"),
                StatLine.Item(value: "0장", label: "찍은 사진"),
                StatLine.Item(value: "0개", label: "남긴 문장"),
            ])
    }
}
