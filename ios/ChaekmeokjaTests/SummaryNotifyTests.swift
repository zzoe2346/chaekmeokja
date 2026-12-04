import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 완료 요약(S11)의 알림 시간 묻기(`v2-SummaryNotify`): 띄우기, 좋아요, 나중에·내림, 권한, 단위, 겹친 누름.
@MainActor
@Suite
struct SummaryNotifyTests {
    @Test("ACT-05 V26b 요약 500 뒤 다시 해 보기 200이면 문장 수가 보이고, 알림을 묻는 요약이면 GET /me 1번 뒤 시트")
    func retriedSummaryContinuesToNotifyAsk() async {
        let harness = await SummaryNotifyHarness.appeared(
            summary: [
                .failure(SummaryNotifyFixtures.serverError),
                .success(SummaryNotifyFixtures.askingSummary(savedCount: 2)),
            ])

        #expect(harness.model.phase == .failed)
        #expect(harness.meAPI.callCount == 0)
        #expect(harness.model.isNotifyAskPresented == false)

        await harness.model.retry()
        await ActionSuggestWaiting.until { harness.model.isNotifyAskPresented }

        #expect(harness.summaryAPI.calls == ["se_1", "se_1"])
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.wrapLeadText == "문장 2개를 남겼어요")
        #expect(harness.meAPI.callCount == 1)
        #expect(harness.model.isNotifyAskPresented)

        let failing = await SummaryNotifyHarness.appeared(summary: [.failure(SummaryNotifyFixtures.serverError)])
        #expect(failing.model.phase == .failed)

        failing.model.confirm()

        #expect(failing.closes.notices == [nil])
    }

    @Test("ACT-06 V28 askNotification true, 알림 꺼짐이면 시트와 오후 9:00. 대조군 false면 시트 없고 GET /me·PATCH 0번")
    func presentsNotifyAskOnlyWhenAsked() async {
        let harness = await SummaryNotifyHarness.appeared(
            me: [.success(SummaryNotifyFixtures.me(reviewEnabled: false, reviewTime: "21:00"))])

        #expect(harness.meAPI.callCount == 1)
        #expect(harness.model.isNotifyAskPresented)
        #expect(harness.model.notifyTime == ReviewTime(hour: 21, minute: 0))
        #expect(harness.model.notifyTimeText == "오후 9:00")

        let notAsking = await SummaryNotifyHarness.appeared(
            summary: [.success(SummaryFixtures.summary(askNotification: false))])
        await ActionSuggestWaiting.settle()

        #expect(notAsking.model.phase == .loaded)
        #expect(notAsking.model.isNotifyAskPresented == false)
        #expect(notAsking.meAPI.callCount == 0)
        #expect(notAsking.settingsAPI.calls.isEmpty)
    }

    @Test("ACT-06 V29 askNotification true, 이미 알림 켬이면 시트 없이 PATCH {notificationAsked: true}만")
    func skipsSheetWhenAlreadyEnabled() async {
        let harness = await SummaryNotifyHarness.appeared(
            me: [.success(SummaryNotifyFixtures.me(reviewEnabled: true, reviewTime: "21:00"))])
        await ActionSuggestWaiting.until { !harness.settingsAPI.calls.isEmpty }
        await ActionSuggestWaiting.settle()

        #expect(harness.model.isNotifyAskPresented == false)
        #expect(harness.settingsAPI.calls == [SettingsChange(notificationAsked: true)])
        #expect(harness.authorizer.requestCallCount == 0)
        #expect(harness.push.registerCount == 0)
    }

    @Test("ACT-06 V29b GET /me 500·연결 실패면 시트와 오후 9:00, PATCH 0번. 대조군 08:30이면 오전 8:30")
    func presentsDefaultTimeWhenMeFails() async {
        let broken = await SummaryNotifyHarness.appeared(me: [.failure(SummaryNotifyFixtures.serverError)])
        await ActionSuggestWaiting.settle()

        #expect(broken.meAPI.callCount == 1)
        #expect(broken.model.isNotifyAskPresented)
        #expect(broken.model.notifyTimeText == "오후 9:00")
        #expect(broken.settingsAPI.calls.isEmpty)

        let offline = await SummaryNotifyHarness.appeared(me: [.failure(SummaryNotifyFixtures.offline)])
        await ActionSuggestWaiting.settle()

        #expect(offline.meAPI.callCount == 1)
        #expect(offline.model.isNotifyAskPresented)
        #expect(offline.model.notifyTimeText == "오후 9:00")
        #expect(offline.settingsAPI.calls.isEmpty)

        let morning = await SummaryNotifyHarness.appeared(
            me: [.success(SummaryNotifyFixtures.me(reviewEnabled: false, reviewTime: "08:30"))])

        #expect(morning.model.isNotifyAskPresented)
        #expect(morning.model.notifyTime == ReviewTime(hour: 8, minute: 30))
        #expect(morning.model.notifyTimeText == "오전 8:30")
    }

    @Test("ACT-06 V30 notDetermined에서 허락, 오후 10:30 고르고 좋아요 → 묻기 1번, 등록 1번 뒤 PATCH, 시트 닫힘")
    func acceptWithGrantedPermissionEnablesReview() async throws {
        let authorizer = SettingsPermissionFakeAuthorizer(status: .notDetermined, grants: true)
        let harness = await SummaryNotifyHarness.appeared(authorizer: authorizer)
        #expect(harness.model.isNotifyAskPresented)

        harness.model.pickNotifyTime(ReviewTime(hour: 22, minute: 30))
        #expect(harness.model.notifyTimeText == "오후 10:30")

        await harness.model.acceptNotify()

        #expect(authorizer.requestCallCount == 1)
        #expect(harness.push.registerCount == 1)
        #expect(
            harness.settingsAPI.calls == [
                SettingsChange(
                    reviewEnabled: true,
                    reviewTime: "22:30",
                    timeZone: SummaryNotifyFixtures.deviceTimeZone,
                    notificationAsked: true
                )
            ])
        let registerIndex = try #require(harness.log.index(of: "register push"))
        let patchIndex = try #require(harness.log.index(of: "PATCH /me/settings"))
        #expect(registerIndex < patchIndex)
        #expect(harness.model.isNotifyAskPresented == false)
        #expect(harness.model.permissionNotice == nil)
    }

    @Test("ACT-06 V31 거절·denied면 PATCH {notificationAsked: true}, 등록 0번, 안내. 대조군 authorized는 등록 1번")
    func acceptWithDeniedPermissionOnlyMarksAsked() async {
        let refusing = SettingsPermissionFakeAuthorizer(status: .notDetermined, grants: false)
        let refused = await SummaryNotifyHarness.appeared(authorizer: refusing)

        await refused.model.acceptNotify()

        #expect(refusing.requestCallCount == 1)
        #expect(refused.settingsAPI.calls == [SettingsChange(notificationAsked: true)])
        #expect(refused.settingsAPI.calls.first?.reviewEnabled == nil)
        #expect(refused.push.registerCount == 0)
        #expect(refused.model.isNotifyAskPresented == false)
        #expect(refused.model.permissionNotice == "기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요")

        let deniedAuthorizer = SettingsPermissionFakeAuthorizer(status: .denied)
        let denied = await SummaryNotifyHarness.appeared(authorizer: deniedAuthorizer)

        await denied.model.acceptNotify()

        #expect(deniedAuthorizer.requestCallCount == 0)
        #expect(denied.settingsAPI.calls == [SettingsChange(notificationAsked: true)])
        #expect(denied.push.registerCount == 0)
        #expect(denied.model.isNotifyAskPresented == false)
        #expect(denied.model.permissionNotice == "기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요")

        let authorizedAuthorizer = SettingsPermissionFakeAuthorizer(status: .authorized)
        let authorized = await SummaryNotifyHarness.appeared(authorizer: authorizedAuthorizer)

        await authorized.model.acceptNotify()

        #expect(authorizedAuthorizer.requestCallCount == 0)
        #expect(authorized.push.registerCount == 1)
        #expect(authorized.settingsAPI.calls.count == 1)
        #expect(authorized.settingsAPI.calls.first?.reviewEnabled == true)
        #expect(authorized.model.isNotifyAskPresented == false)
        #expect(authorized.model.permissionNotice == nil)
    }

    @Test("ACT-06 V32 좋아요 PATCH 500이면 시트에 남고 오류 문구, 다시 좋아요 200이면 닫히고 PATCH 합 2번")
    func acceptFailureKeepsSheetForRetry() async {
        let harness = await SummaryNotifyHarness.appeared(
            settings: [
                .failure(SummaryNotifyFixtures.serverError),
                .success(SummaryNotifyFixtures.settings()),
            ],
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized)
        )

        await harness.model.acceptNotify()

        #expect(harness.settingsAPI.calls.count == 1)
        #expect(harness.model.isNotifyAskPresented)
        #expect(harness.model.notifyError == "저장하지 못했어요. 다시 해 주세요")

        await harness.model.acceptNotify()

        #expect(harness.settingsAPI.calls.count == 2)
        #expect(harness.settingsAPI.calls.allSatisfy { $0.reviewEnabled == true })
        #expect(harness.model.isNotifyAskPresented == false)
    }

    @Test("ACT-06 V33 나중에·내림은 PATCH {notificationAsked: true} 1번, 묻기 0번, 시트 닫힘. 500이어도 다시 보내지 않음")
    func declineMarksAskedOnce() async {
        let later = await SummaryNotifyHarness.appeared()

        await later.model.declineNotify()

        #expect(later.settingsAPI.calls == [SettingsChange(notificationAsked: true)])
        #expect(later.authorizer.requestCallCount == 0)
        #expect(later.push.registerCount == 0)
        #expect(later.model.isNotifyAskPresented == false)

        let dismissed = await SummaryNotifyHarness.appeared()

        await dismissed.model.declineNotify()

        #expect(dismissed.settingsAPI.calls == [SettingsChange(notificationAsked: true)])
        #expect(dismissed.authorizer.requestCallCount == 0)
        #expect(dismissed.model.isNotifyAskPresented == false)

        let failing = await SummaryNotifyHarness.appeared(settings: [.failure(SummaryNotifyFixtures.serverError)])

        await failing.model.declineNotify()
        await ActionSuggestWaiting.settle()

        #expect(failing.settingsAPI.calls == [SettingsChange(notificationAsked: true)])
        #expect(failing.model.isNotifyAskPresented == false)
    }

    @Test("ACT-06 V34 단위 15면 분 칸 00·15·30·45와 안내. 21:40, 단위 30이면 오후 9:00")
    func followsReviewTimeStep() async {
        let quarter = await SummaryNotifyHarness.appeared(
            config: SummaryNotifyFixtures.config(reviewTimeStepMinutes: 15))

        #expect(quarter.model.isNotifyAskPresented)
        #expect(quarter.model.notifyMinuteOptions == [0, 15, 30, 45])
        #expect(quarter.model.notifyStepText == "15분 단위로 고를 수 있어요. 설정에서 언제든 바꿔요")

        let half = await SummaryNotifyHarness.appeared(
            me: [.success(SummaryNotifyFixtures.me(reviewEnabled: false, reviewTime: "21:40"))],
            config: SummaryNotifyFixtures.config(reviewTimeStepMinutes: 30)
        )

        #expect(half.model.isNotifyAskPresented)
        #expect(half.model.notifyTime == ReviewTime(hour: 21, minute: 0))
        #expect(half.model.notifyTimeText == "오후 9:00")
    }

    @Test("ACT-06 V35 응답 전 좋아요 두 번은 PATCH 1번, 좋아요 응답 전 나중에·내림도 PATCH 합 1번(좋아요 본문)")
    func overlappingTapsSendOnePatch() async {
        let twiceGate = ActionGate()
        let twice = await SummaryNotifyHarness.appeared(
            settings: [.success(SummaryNotifyFixtures.settings(), gate: twiceGate)],
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized)
        )

        let firstAccept = Task { await twice.model.acceptNotify() }
        await ActionSuggestWaiting.until { twiceGate.arrivedCount == 1 }
        #expect(twice.model.isNotifySaving)
        let secondAccept = Task { await twice.model.acceptNotify() }
        await ActionSuggestWaiting.settle()

        #expect(twice.settingsAPI.calls.count == 1)

        twiceGate.open()
        await firstAccept.value
        await secondAccept.value
        await ActionSuggestWaiting.settle()

        #expect(twice.settingsAPI.calls.count == 1)
        #expect(twice.model.isNotifyAskPresented == false)

        let mixedGate = ActionGate()
        let mixed = await SummaryNotifyHarness.appeared(
            settings: [.success(SummaryNotifyFixtures.settings(), gate: mixedGate)],
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized)
        )
        mixed.model.pickNotifyTime(ReviewTime(hour: 22, minute: 30))

        let accept = Task { await mixed.model.acceptNotify() }
        await ActionSuggestWaiting.until { mixedGate.arrivedCount == 1 }
        let later = Task { await mixed.model.declineNotify() }
        let dismiss = Task { await mixed.model.declineNotify() }
        await ActionSuggestWaiting.settle()

        #expect(mixed.settingsAPI.calls.count == 1)

        mixedGate.open()
        await accept.value
        await later.value
        await dismiss.value
        await ActionSuggestWaiting.settle()

        #expect(
            mixed.settingsAPI.calls == [
                SettingsChange(
                    reviewEnabled: true,
                    reviewTime: "22:30",
                    timeZone: SummaryNotifyFixtures.deviceTimeZone,
                    notificationAsked: true
                )
            ])
        #expect(mixed.model.isNotifyAskPresented == false)
    }
}
