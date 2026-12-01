import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝 감상 시트를 닫는 순서(SEO-237). SwiftUI가 실제로 부르는 순서를 모델로 재현한다.
///
/// - 밀어 닫기: 시트 binding의 set(false)가 `Task { await model.dismissEndSheet() }`를 띄우고, 그 Task가 돌기 전에
///   `onDismiss`가 `model.endSheetDidDismiss()`를 부른다. 그래서 닫힘 알림이 먼저, 닫기 처리가 뒤.
/// - 닫기 버튼: `dismissEndSheet()`가 먼저 끝나고, 시트가 내려간 뒤 `endSheetDidDismiss()`.
@MainActor
@Suite
struct SummaryEndSheetDismissOrderTests {
    private typealias Fixtures = SummaryFeelingFixtures

    @Test(
        "SEO-237 V1 hl_2에 글 쓰고 다음, hl_3에 글 쓰고 밀어 닫음(닫힘 알림 먼저, 닫기 처리 뒤) → PUT 2번(쓴 글 그대로), 서버 감상에 hl_3 글, 시트 닫힘. 대조군: 안 쓰고 밀어 닫음 → PUT 0번"
    )
    func swipeSavesWrittenMemo() async throws {
        let harness = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        let model = harness.model
        model.confirm()
        try #require(model.currentFeelingEditor).setMemo("첫 글")
        await model.nextFeeling()
        try #require(model.currentFeelingEditor).setMemo("밀어 닫기 전에 쓴 글")

        await swipeDismiss(model)

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "첫 글"),
                FeelingCall(id: "hl_3", rating: nil, emotions: [], memo: "밀어 닫기 전에 쓴 글"),
            ])
        #expect(harness.server.serverFeeling(id: "hl_2")?.memo == "첫 글")
        #expect(harness.server.serverFeeling(id: "hl_3")?.memo == "밀어 닫기 전에 쓴 글")
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)

        // 대조군: 쓴 것이 없으면 보내지 않는다.
        let blank = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        blank.model.confirm()

        await swipeDismiss(blank.model)

        #expect(blank.server.callCount(.feeling) == 0)
        #expect(blank.model.isEndSheetPresented == false)
    }

    @Test(
        "SEO-237 V2 알림 묻기가 남은 채 감상 단계에서 글 쓰고 밀어 닫음(닫힘 알림 먼저) → PUT 1번, PATCH {notificationAsked: true} 1번, 권한 묻기 0번. 알림 단계에서 밀어 닫아도 PATCH 같은 1번. 대조군: 나중에 → PATCH 같은 1번"
    )
    func swipeWithNotifyEndsLikeLater() async throws {
        let feeling = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        feeling.model.confirm()
        try #require(feeling.model.currentFeelingEditor).setMemo("알림 전에 쓴 글")

        await swipeDismiss(feeling.model)

        #expect(feeling.server.feelingCalls == [FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "알림 전에 쓴 글")])
        #expect(feeling.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(feeling.authorizer.requestCallCount == 0)
        #expect(feeling.push.registerCount == 0)
        #expect(feeling.model.isNotifyAskPresented == false)
        #expect(feeling.model.isEndSheetPresented == false)

        // 알림 단계(감상은 건너뜀)에서 밀어 닫음.
        let notify = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        notify.model.confirm()
        try #require(notify.model.currentFeelingEditor).setMemo("건너뛴 글")
        notify.model.skipFeelings()
        await ActionSuggestWaiting.settle()
        #expect(notify.model.endStep == .notify)

        await swipeDismiss(notify.model)

        #expect(notify.server.callCount(.feeling) == 0)
        #expect(notify.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(notify.authorizer.requestCallCount == 0)
        #expect(notify.push.registerCount == 0)
        #expect(notify.model.isNotifyAskPresented == false)
        #expect(notify.model.isEndSheetPresented == false)

        // 대조군: 알림 단계의 "나중에".
        let later = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        later.model.confirm()
        later.model.skipFeelings()

        await later.model.declineNotify()
        later.model.endSheetDidDismiss()

        #expect(later.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(later.authorizer.requestCallCount == 0)
        #expect(later.model.isNotifyAskPresented == false)
        #expect(later.closes.notices == [nil])
    }

    @Test(
        "SEO-237 V3 글 쓰고 닫기 버튼(닫기 처리 먼저, 닫힘 알림 뒤) → PUT 1번(쓴 글), 같은 글로 밀어 닫기 순서도 PUT 1번. 대조군: 글 쓰다 건너뛰기 뒤 닫힘 알림·닫기 처리가 와도 → PUT 0번"
    )
    func closeButtonSavesAndSkipSendsNothing() async throws {
        let button = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        button.model.confirm()
        try #require(button.model.currentFeelingEditor).setMemo("닫기 전에 쓴 글")

        await button.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()
        button.model.endSheetDidDismiss()

        #expect(button.server.feelingCalls == [FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "닫기 전에 쓴 글")])
        #expect(button.server.serverFeeling(id: "hl_2")?.memo == "닫기 전에 쓴 글")
        #expect(button.closes.notices == [nil])

        let swipe = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        swipe.model.confirm()
        try #require(swipe.model.currentFeelingEditor).setMemo("닫기 전에 쓴 글")

        await swipeDismiss(swipe.model)

        #expect(swipe.server.feelingCalls == [FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "닫기 전에 쓴 글")])
        #expect(swipe.server.serverFeeling(id: "hl_2")?.memo == "닫기 전에 쓴 글")
        #expect(swipe.closes.notices == [nil])

        // 대조군: 건너뛰기는 쓰던 글을 보내지 않는다. 뒤이어 닫힘 알림과 닫기 처리가 와도 그대로.
        let skipping = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        skipping.model.confirm()
        try #require(skipping.model.currentFeelingEditor).setMemo("닫기 전에 쓴 글")

        skipping.model.skipFeelings()
        await ActionSuggestWaiting.settle()
        await swipeDismiss(skipping.model)

        #expect(skipping.server.callCount(.feeling) == 0)
        #expect(skipping.server.serverFeeling(id: "hl_2") == nil)
        #expect(skipping.closes.notices == [nil])
    }

    @Test(
        "SEO-237 V4 알림 묻기가 남은 채 글 쓰고 밀어 닫음, 첫 PUT 응답 전에 두 경로가 다 돎 → PUT 1번·PATCH 1번·세션 닫기 1번. 대조군: 닫기 버튼 순서, 버튼 PUT 응답 전에 닫힘 알림이 와도 → 각각 1번",
        .timeLimit(.minutes(1))
    )
    func savesOnceWhenPathsOverlap() async throws {
        let written = FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "한 번만 보낼 글")

        // 밀어 닫기: 첫 PUT을 붙잡아 두 경로가 겹치게 한다.
        let swipe = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        swipe.model.confirm()
        try #require(swipe.model.currentFeelingEditor).setMemo("한 번만 보낼 글")
        swipe.server.hold(.feeling, call: 1)

        swipe.model.endSheetDidDismiss()
        let swipeDismissing = Task { await swipe.model.dismissEndSheet() }
        await ActionSuggestWaiting.settle()

        #expect(swipe.server.callCount(.feeling) == 1)

        swipe.server.release(.feeling, call: 1)
        await swipeDismissing.value
        await ActionSuggestWaiting.settle()

        #expect(swipe.server.feelingCalls == [written])
        #expect(swipe.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(swipe.closes.notices == [nil])

        // 대조군: 닫기 버튼 순서.
        let button = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        button.model.confirm()
        try #require(button.model.currentFeelingEditor).setMemo("한 번만 보낼 글")

        await button.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()
        button.model.endSheetDidDismiss()
        await ActionSuggestWaiting.settle()

        #expect(button.server.feelingCalls == [written])
        #expect(button.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(button.closes.notices == [nil])

        // 대조군: 닫기 버튼의 PUT 응답 전에 시트가 다 내려가 닫힘 알림이 옴.
        let early = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2, askNotification: true))
        early.model.confirm()
        try #require(early.model.currentFeelingEditor).setMemo("한 번만 보낼 글")
        early.server.hold(.feeling, call: 1)

        let earlyDismissing = Task { await early.model.dismissEndSheet() }
        await ActionSuggestWaiting.settle()
        early.model.endSheetDidDismiss()
        await ActionSuggestWaiting.settle()

        #expect(early.server.callCount(.feeling) == 1)

        early.server.release(.feeling, call: 1)
        await earlyDismissing.value
        await ActionSuggestWaiting.settle()

        #expect(early.server.feelingCalls == [written])
        #expect(early.settingsAPI.calls == [Fixtures.askedOnlyChange])
        #expect(early.closes.notices == [nil])
    }

    @Test(
        "SEO-237 V5 글 쓰고 밀어 닫기 순서 → 닫힘 알림 전에는 세션 화면 안 닫힘, 닫힘 알림 바로 뒤 [nil], 뒤늦은 닫기 처리 뒤에도 [nil]이고 쓴 글 PUT 1번. 대조군: 닫기 버튼 순서는 닫기 처리 뒤 비어 있고 닫힘 알림 뒤 [nil]"
    )
    func sessionClosesAfterSheetDismissed() async throws {
        let swipe = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        swipe.model.confirm()
        try #require(swipe.model.currentFeelingEditor).setMemo("세션을 닫기 전에 쓴 글")

        #expect(swipe.closes.notices.isEmpty)

        swipe.model.endSheetDidDismiss()

        #expect(swipe.closes.notices == [nil])

        await swipe.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()

        #expect(swipe.closes.notices == [nil])
        #expect(
            swipe.server.feelingCalls == [FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "세션을 닫기 전에 쓴 글")])

        // 대조군: 닫기 버튼 순서.
        let button = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        button.model.confirm()
        try #require(button.model.currentFeelingEditor).setMemo("세션을 닫기 전에 쓴 글")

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
