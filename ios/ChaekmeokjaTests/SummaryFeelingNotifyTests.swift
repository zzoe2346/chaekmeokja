import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 끝 시트의 알림 묻기(SEO-208): 순서, 좋아요, 권한 거절 문구. 감상 장은 SEO-275에서 끝 시트에서 빠졌다.
@MainActor
@Suite
struct SummaryFeelingNotifyTests {
    private typealias Fixtures = SummaryFeelingFixtures

    @Test(
        "SEO-208 V9 저장 2개·알림 묻기 → 요약 닫기 전 시트 없음, 요약 닫기 뒤 같은 시트가 바로 알림 단계(감상 장 없음, SEO-275), 좋아요 → PATCH 1번(22:30) 뒤 시트 닫힘, 닫힌 뒤 세션 화면 닫힘"
    )
    func notifyStepComesRightAfterConfirm() async throws {
        let harness = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true),
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized)
        )
        let model = harness.model

        // 알림 묻기 판단은 지금처럼 요약을 받은 뒤. 화면에는 아직 띄우지 않는다.
        #expect(harness.meAPI.callCount == 1)
        #expect(model.isNotifyAskPresented)
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)
        #expect(harness.settingsAPI.calls.isEmpty)

        model.confirm()

        #expect(model.endStep == .notify)
        #expect(model.isEndSheetPresented)
        #expect(harness.server.callCount(.feeling) == 0)
        #expect(harness.settingsAPI.calls.isEmpty)
        #expect(harness.closes.notices.isEmpty)

        model.pickNotifyTime(ReviewTime(hour: 22, minute: 30))
        await model.acceptNotify()

        #expect(harness.settingsAPI.calls == [Fixtures.acceptChange(reviewTime: "22:30")])
        #expect(harness.push.registerCount == 1)
        #expect(model.isNotifyAskPresented == false)
        #expect(model.isEndSheetPresented == false)
        #expect(harness.closes.notices.isEmpty)

        model.endSheetDidDismiss()

        #expect(harness.closes.notices == [nil])
    }

    @Test(
        "SEO-208 V12 알림 단계에서 좋아요, 권한 거절 → PATCH {notificationAsked: true}, 시트 닫힌 뒤 세션 화면이 \"기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요\"로 닫힘. 대조군: 나중에 → 문구 nil"
    )
    func deniedNoticeGoesToLibrary() async throws {
        let denied = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true),
            authorizer: SettingsPermissionFakeAuthorizer(status: .denied)
        )
        denied.model.confirm()

        await denied.model.acceptNotify()

        #expect(denied.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(denied.push.registerCount == 0)
        #expect(denied.model.isEndSheetPresented == false)
        #expect(denied.closes.notices.isEmpty)

        denied.model.endSheetDidDismiss()

        #expect(denied.closes.notices == ["기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요"])

        let later = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true),
            authorizer: SettingsPermissionFakeAuthorizer(status: .denied)
        )
        later.model.confirm()

        await later.model.declineNotify()
        later.model.endSheetDidDismiss()

        #expect(later.closes.notices == [nil])
    }
}
