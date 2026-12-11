import APIClient
import Testing

@testable import Chaekmeokja

/// 찍기 전 시트에서 이미 있던 Apple 계정으로 바뀌면, 미룬 독서 시작(게스트의 책)을 버리고 탭 화면을 새로 만든다.
/// 시트를 취소하면 미룬 일을 부르지 않는다.
@MainActor
@Suite
struct GuestAccountSwitchTests {
    private func startedGuest(switchesAccount: Bool) async throws -> OnboardingHarness {
        let harness = OnboardingHarness(signedIn: false, switchesAccount: switchesAccount)
        await harness.model.start()
        try await harness.model.startAsGuest()
        return harness
    }

    @Test("이미 있던 Apple 계정으로 바뀜 → 시트가 닫힌 뒤 미룬 시작을 부르지 않고 탭 화면 번호가 1 오름. 대조군: 새로 붙이면 미룬 시작을 부르고 번호 그대로")
    func switchedAccountDropsDeferredStart() async throws {
        let switched = try await startedGuest(switchesAccount: true)
        var started = 0
        _ = switched.model.requireAgreementBeforeCapture { started += 1 }
        let before = switched.model.tabsRevision
        try await switched.model.signInBeforeCapture()
        switched.model.captureAgreementDismissed()
        #expect(started == 0)
        #expect(switched.model.tabsRevision == before + 1)

        // 대조군
        let linked = try await startedGuest(switchesAccount: false)
        var linkedStarted = 0
        _ = linked.model.requireAgreementBeforeCapture { linkedStarted += 1 }
        let linkedBefore = linked.model.tabsRevision
        try await linked.model.signInBeforeCapture()
        linked.model.captureAgreementDismissed()
        #expect(linkedStarted == 1)
        #expect(linked.model.tabsRevision == linkedBefore)
    }

    @Test("게스트가 시트에서 취소 → 닫힌 뒤 미룬 시작을 부르지 않고 게스트 그대로. 대조군: 다시 시작을 누르면 시트가 또 뜸")
    func cancelDropsDeferredStart() async throws {
        let harness = try await startedGuest(switchesAccount: false)
        var started = 0
        _ = harness.model.requireAgreementBeforeCapture { started += 1 }

        harness.model.cancelCaptureAgreement()
        harness.model.captureAgreementDismissed()
        #expect(started == 0)
        #expect(harness.model.isGuest)
        #expect(!harness.model.isCaptureAgreementPresented)

        // 대조군
        #expect(!harness.model.requireAgreementBeforeCapture { started += 1 })
        #expect(harness.model.isCaptureAgreementPresented)
    }
}
