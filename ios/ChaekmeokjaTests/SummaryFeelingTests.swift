import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서를 마친 뒤 방금 남긴 문장(SEO-208): 받는 순서와 쪽, 문장 0개. 감상 장은 SEO-275에서 되짚어 보기 뒤 울림 장으로 옮겼다.
@MainActor
@Suite
struct SummaryFeelingTests {
    private typealias Fixtures = SummaryFeelingFixtures
    private typealias Item = SummaryModel.FeelingItem

    @Test(
        "SEO-208 V1 저장 2개, 이 책 목록(최신순) hl_3·hl_2·hl_1 → 방금 남긴 문장 hl_2·hl_3(저장 순서), 요약 닫기 뒤 감상 장 없이(SEO-275) 세션 화면 닫힘, PUT 0번. 대조군: 닫기 전에는 시트 없음"
    )
    func confirmClosesWithoutFeelingStep() async throws {
        let harness = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        let model = harness.model

        #expect(harness.sessionAPI.calls == ["se_1"])
        #expect(harness.highlightsAPI.calls == [SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: nil)])
        let sessionIndex = try #require(harness.log.index(of: "GET /sessions/se_1"))
        let listIndex = try #require(harness.log.index(of: "GET /highlights"))
        #expect(sessionIndex < listIndex)
        #expect(
            model.feelingItems == [
                Item(id: "hl_2", text: "작은 습관이 큰 차이를 만든다"),
                Item(id: "hl_3", text: "새는 알에서 나오려고 투쟁한다"),
            ])
        // 대조군: 요약을 닫기 전에는 끝 시트가 없다.
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)
        #expect(harness.closes.notices.isEmpty)

        model.confirm()

        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)
        #expect(harness.closes.notices == [nil])
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-208 V3 저장 3개, 첫 쪽 hl_3·hl_2와 nextCursor c2 → 다음 쪽도 받아 hl_1·hl_2·hl_3. 대조군: 저장 2개면 첫 쪽만(목록 1번), hl_2·hl_3"
    )
    func loadsNextPageWhenShort() async throws {
        let firstPage = Fixtures.page([Fixtures.hl3, Fixtures.hl2], next: "c2")
        let morePages: [String: Result<HighlightPage, APIError>] = ["c2": .success(Fixtures.page([Fixtures.hl1]))]

        let three = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 3), firstPage: .success(firstPage), morePages: morePages)

        #expect(
            three.highlightsAPI.calls == [
                SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: nil),
                SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: "c2"),
            ])
        #expect(three.model.feelingItems.map(\.id) == ["hl_1", "hl_2", "hl_3"])

        let two = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2), firstPage: .success(firstPage), morePages: morePages)

        #expect(two.highlightsAPI.calls == [SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: nil)])
        #expect(two.model.feelingItems.map(\.id) == ["hl_2", "hl_3"])
    }

    @Test(
        "SEO-208 V7 저장 0개 → 문장 목록 0번, 요약 닫기가 바로 세션 화면을 닫음. 대조군: 저장 2개면 목록 1번, 방금 남긴 문장 2개"
    )
    func zeroSavedSkipsFeelingStep() async throws {
        let zero = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 0))

        #expect(zero.highlightsAPI.calls.isEmpty)
        #expect(zero.model.feelingItems.isEmpty)

        zero.model.confirm()

        #expect(zero.closes.notices == [nil])
        #expect(zero.model.endStep == nil)
        #expect(zero.model.isEndSheetPresented == false)

        let two = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))

        #expect(two.highlightsAPI.calls.count == 1)
        #expect(two.model.feelingItems.map(\.id) == ["hl_2", "hl_3"])
    }
}
