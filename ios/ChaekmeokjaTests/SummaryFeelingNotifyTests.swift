import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 감상 단계 뒤의 알림 묻기(SEO-208): 순서, 단계 점, 좋아요·나중에·밀어 닫기, 권한 거절 문구.
@MainActor
@Suite
struct SummaryFeelingNotifyTests {
    private typealias Fixtures = SummaryFeelingFixtures

    @Test(
        "SEO-208 V9 저장 2개·알림 묻기 → 요약 닫기 전 시트 없음, 감상 2장 뒤 같은 시트 알림 단계(점 3칸 중 3번째), 좋아요 → PATCH 1번(22:30) 뒤 시트 닫힘, 닫힌 뒤 세션 화면 닫힘"
    )
    func notifyStepComesAfterFeelings() async throws {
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

        #expect(model.endStep == .feeling(index: 0))
        #expect(model.endStepCount == 3)
        #expect(model.endStepIndex == 0)

        await model.nextFeeling()

        #expect(model.endStep == .feeling(index: 1))
        #expect(model.endStepIndex == 1)
        #expect(model.isEndSheetPresented)

        await model.nextFeeling()

        #expect(model.endStep == .notify)
        #expect(model.endStepIndex == 2)
        #expect(model.endStepCount == 3)
        #expect(model.isEndSheetPresented)
        #expect(model.currentFeelingEditor == nil)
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
        "SEO-208 V10 알림 묻기가 남았을 때 건너뛰기 → 알림 단계, PUT 0번·PATCH 0번, 나중에 → PATCH {notificationAsked: true} 1번. 대조군: 문장 목록 500이면 요약 닫기 뒤 바로 알림 단계(점 1칸)"
    )
    func skipGoesToNotifyStep() async throws {
        let harness = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        let model = harness.model
        model.confirm()
        try #require(model.currentFeelingEditor).setMemo("쓰다 만 감상")

        model.skipFeelings()
        await ActionSuggestWaiting.settle()

        #expect(model.endStep == .notify)
        #expect(model.endStepIndex == 2)
        #expect(model.isEndSheetPresented)
        #expect(harness.server.callCount(.feeling) == 0)
        #expect(harness.settingsAPI.calls.isEmpty)
        #expect(harness.closes.notices.isEmpty)

        await model.declineNotify()

        #expect(harness.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(harness.authorizer.requestCallCount == 0)
        #expect(model.isEndSheetPresented == false)
        #expect(harness.closes.notices.isEmpty)

        model.endSheetDidDismiss()

        #expect(harness.closes.notices == [nil])

        let noList = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true),
            firstPage: .failure(Fixtures.serverError)
        )
        noList.model.confirm()

        #expect(noList.model.endStep == .notify)
        #expect(noList.model.endStepCount == 1)
        #expect(noList.model.endStepIndex == 0)
        #expect(noList.model.isEndSheetPresented)
        #expect(noList.closes.notices.isEmpty)
    }

    @Test(
        "SEO-208 V11 알림 묻기가 남은 채 감상 단계에서 시트를 밀어 닫음 → 쓴 글 PUT 1번, PATCH {notificationAsked: true} 1번, 권한 묻기 0번, 시트 닫힘, 닫힌 뒤 세션 화면 닫힘"
    )
    func dismissDuringFeelingMarksNotifyAsked() async throws {
        let harness = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        let model = harness.model
        model.confirm()
        try #require(model.currentFeelingEditor).setMemo("알림 전에 쓴 글")

        await model.dismissEndSheet()
        await ActionSuggestWaiting.settle()

        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "알림 전에 쓴 글")])
        #expect(harness.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(harness.authorizer.requestCallCount == 0)
        #expect(harness.push.registerCount == 0)
        #expect(model.isNotifyAskPresented == false)
        #expect(model.endStep == nil)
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
        denied.model.skipFeelings()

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
        later.model.skipFeelings()

        await later.model.declineNotify()
        later.model.endSheetDidDismiss()

        #expect(later.closes.notices == [nil])
    }
}
