import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝 시트에서 감상 장이 빠지고 알림 묻기만 남는지(SEO-275). 감상은 되짚어 보기 뒤 울림 장에서 남긴다.
@MainActor
@Suite
struct SummaryEndSheetNotifyOnlyTests {
    private typealias Fixtures = SummaryFeelingFixtures

    @Test(
        "SEO-275 V15 저장 2개·알림 묻기 → 요약 닫기 뒤 끝 시트가 바로 알림 묻기(감상 장 없음), PUT 0번, 세션 화면 안 닫힘, 방금 남긴 문장 hl_2·hl_3은 그대로. 대조군: 알림 묻기 없음 → 끝 시트 없이 세션 화면 닫힘"
    )
    func endSheetOnlyAsksNotify() async throws {
        let asking = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        let model = asking.model

        #expect(model.recentSentences.map(\.id) == ["hl_2", "hl_3"])
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)

        model.confirm()

        #expect(model.endStep == .notify)
        #expect(model.isEndSheetPresented)
        #expect(model.isNotifyAskPresented)
        #expect(asking.server.callCount(.feeling) == 0)
        #expect(asking.closes.notices.isEmpty)

        await model.declineNotify()
        model.endSheetDidDismiss()

        #expect(asking.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(asking.server.callCount(.feeling) == 0)
        #expect(asking.closes.notices == [nil])

        // 대조군: 물을 필요가 없으면 끝 시트 없이 닫힌다.
        let quiet = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))

        #expect(quiet.model.recentSentences.map(\.id) == ["hl_2", "hl_3"])

        quiet.model.confirm()

        #expect(quiet.closes.notices == [nil])
        #expect(quiet.model.endStep == nil)
        #expect(quiet.model.isEndSheetPresented == false)
        #expect(quiet.server.callCount(.feeling) == 0)
        #expect(quiet.settingsAPI.calls.isEmpty)
    }
}
