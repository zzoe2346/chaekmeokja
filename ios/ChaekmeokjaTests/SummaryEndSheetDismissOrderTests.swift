import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝 시트를 닫는 순서(SEO-237). SwiftUI가 실제로 부르는 순서를 모델로 재현한다.
/// 감상 장은 SEO-275에서 끝 시트에서 빠져, 알림 묻기 단계로 본다.
///
/// - 밀어 닫기: 시트 binding의 set(false)가 `Task { await model.dismissEndSheet() }`를 띄우고, 그 Task가 돌기 전에
///   `onDismiss`가 `model.endSheetDidDismiss()`를 부른다. 그래서 닫힘 알림이 먼저, 닫기 처리가 뒤.
/// - 닫기 버튼: `dismissEndSheet()`가 먼저 끝나고, 시트가 내려간 뒤 `endSheetDidDismiss()`.
@MainActor
@Suite
struct SummaryEndSheetDismissOrderTests {
    private typealias Fixtures = SummaryFeelingFixtures

    @Test(
        "SEO-237 V2 알림 묻기가 남은 채 알림 단계에서 밀어 닫음(닫힘 알림 먼저) → PATCH {notificationAsked: true} 1번, 권한 묻기 0번, 등록 0번, PUT 0번(감상 장 없음, SEO-275). 대조군: 나중에 → PATCH 같은 1번"
    )
    func swipeWithNotifyEndsLikeLater() async throws {
        let notify = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        notify.model.confirm()
        #expect(notify.model.endStep == .notify)

        await swipeDismiss(notify.model)

        #expect(notify.server.callCount(.feeling) == 0)
        #expect(notify.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(notify.authorizer.requestCallCount == 0)
        #expect(notify.push.registerCount == 0)
        #expect(notify.model.isNotifyAskPresented == false)
        #expect(notify.model.isEndSheetPresented == false)
        #expect(notify.closes.notices == [nil])

        // 대조군: 알림 단계의 "나중에".
        let later = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        later.model.confirm()

        await later.model.declineNotify()
        later.model.endSheetDidDismiss()

        #expect(later.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(later.authorizer.requestCallCount == 0)
        #expect(later.model.isNotifyAskPresented == false)
        #expect(later.closes.notices == [nil])
    }

    @Test(
        "SEO-237 V4 알림 단계에서 밀어 닫음, PATCH 응답 전에 두 경로가 다 돎 → PATCH 1번·세션 닫기 1번. 대조군: 닫기 버튼 순서, 버튼 PATCH 응답 전에 닫힘 알림이 와도 → 각각 1번",
        .timeLimit(.minutes(1))
    )
    func savesOnceWhenPathsOverlap() async throws {
        // 밀어 닫기: PATCH를 붙잡아 두 경로가 겹치게 한다.
        let swipeGate = ActionGate()
        let swipe = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true),
            settings: [.success(SummaryNotifyFixtures.settings(), gate: swipeGate)])
        swipe.model.confirm()

        swipe.model.endSheetDidDismiss()
        let swipeDismissing = Task { await swipe.model.dismissEndSheet() }
        await ActionSuggestWaiting.settle()

        #expect(swipe.settingsAPI.calls.count == 1)

        swipeGate.open()
        await swipeDismissing.value
        await ActionSuggestWaiting.settle()

        #expect(swipe.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(swipe.closes.notices == [nil])

        // 대조군: 닫기 버튼 순서.
        let button = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        button.model.confirm()

        await button.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()
        button.model.endSheetDidDismiss()
        await ActionSuggestWaiting.settle()

        #expect(button.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(button.closes.notices == [nil])

        // 대조군: 닫기 버튼의 PATCH 응답 전에 시트가 다 내려가 닫힘 알림이 옴.
        let earlyGate = ActionGate()
        let early = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true),
            settings: [.success(SummaryNotifyFixtures.settings(), gate: earlyGate)])
        early.model.confirm()

        let earlyDismissing = Task { await early.model.dismissEndSheet() }
        await ActionSuggestWaiting.settle()
        early.model.endSheetDidDismiss()
        await ActionSuggestWaiting.settle()

        #expect(early.settingsAPI.calls.count == 1)

        earlyGate.open()
        await earlyDismissing.value
        await ActionSuggestWaiting.settle()

        #expect(early.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(early.closes.notices == [nil])
    }

    @Test(
        "SEO-237 V5 알림 단계에서 밀어 닫기 순서 → 닫힘 알림 전에는 세션 화면 안 닫힘, 닫힘 알림 바로 뒤 [nil], 뒤늦은 닫기 처리 뒤에도 [nil]이고 PATCH 1번. 대조군: 닫기 버튼 순서는 닫기 처리 뒤 비어 있고 닫힘 알림 뒤 [nil]"
    )
    func sessionClosesAfterSheetDismissed() async throws {
        let swipe = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        swipe.model.confirm()

        #expect(swipe.closes.notices.isEmpty)

        swipe.model.endSheetDidDismiss()

        #expect(swipe.closes.notices == [nil])

        await swipe.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()

        #expect(swipe.closes.notices == [nil])
        #expect(swipe.settingsAPI.calls == [Fixtures.askedOnlyChange])

        // 대조군: 닫기 버튼 순서.
        let button = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        button.model.confirm()

        await button.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()

        #expect(button.closes.notices.isEmpty)

        button.model.endSheetDidDismiss()

        #expect(button.closes.notices == [nil])
    }

    /// 밀어 닫기 순서: 닫힘 알림(`onDismiss`)이 먼저, binding set이 띄운 닫기 처리가 뒤. 뒤에서 도는 저장이 끝나도록 양보한다.
    private func swipeDismiss(_ model: SummaryModel) async {
        model.endSheetDidDismiss()
        await model.dismissEndSheet()
        await ActionSuggestWaiting.settle()
    }
}
