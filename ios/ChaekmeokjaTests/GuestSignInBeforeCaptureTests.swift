import APIClient
import Testing

@testable import Chaekmeokja

/// 게스트가 처음 실제로 찍기 전: Apple 로그인(게스트 계정에 붙이기)과 약관 동의를 한 시트에서 받는다.
@MainActor
@Suite
struct GuestSignInBeforeCaptureTests {
    private func startedGuest(
        apple: FakeAppleAuthorizer = FakeAppleAuthorizer(.success(SignInFixtures.authorization)),
        switchesAccount: Bool = false,
        agreementAPI: FakeAgreementAPI = FakeAgreementAPI(.success(()))
    ) async throws -> OnboardingHarness {
        let harness = OnboardingHarness(
            signedIn: false, apple: apple, switchesAccount: switchesAccount, agreementAPI: agreementAPI)
        await harness.model.start()
        try await harness.model.startAsGuest()
        return harness
    }

    @Test("게스트가 시트에서 Apple로 계속하기 → 게스트 ID로 한 번 붙이고 약관을 보낸 뒤 시트를 닫고 미룬 찍기를 연다. 그 뒤 찍기는 시트 없이 열린다")
    func signInThenCapture() async throws {
        let harness = try await startedGuest()
        var opened = 0
        #expect(!harness.model.requireAgreementBeforeCapture { opened += 1 })
        #expect(harness.model.isCaptureAgreementPresented)

        try await harness.model.signInBeforeCapture()

        #expect(harness.authAPI.linkedGuestIDs == ["us_onboarding"])
        #expect(harness.agreementAPI.callCount == 1)
        #expect(!harness.model.isGuest)
        #expect(!harness.store.isGuest)
        #expect(!harness.model.isCaptureAgreementPresented)
        harness.model.captureAgreementDismissed()
        #expect(opened == 1)
        #expect(harness.model.requireAgreementBeforeCapture { opened += 1 })
        #expect(!harness.model.isCaptureAgreementPresented)
    }

    @Test("이미 있던 Apple 계정으로 바뀌면 → 예시 책 기록을 지우고 게스트가 아니다 / 새로 붙이면 예시 책 기록이 남는다(대조)")
    func switchedAccountDropsSample() async throws {
        let switched = try await startedGuest(switchesAccount: true)
        _ = switched.model.requireAgreementBeforeCapture {}
        try await switched.model.signInBeforeCapture()
        #expect(switched.store.sampleBookId == nil)
        #expect(switched.store.sampleSessionId == nil)
        #expect(!switched.model.isGuest)

        let linked = try await startedGuest(switchesAccount: false)
        _ = linked.model.requireAgreementBeforeCapture {}
        try await linked.model.signInBeforeCapture()
        #expect(linked.store.sampleBookId == "bk_sample")
        #expect(!linked.model.isGuest)
    }

    @Test("Apple 창을 취소하면 → 붙이지 않고 약관도 보내지 않는다. 게스트 그대로, 시트도 그대로")
    func appleCancelKeepsGuest() async throws {
        let harness = try await startedGuest(apple: FakeAppleAuthorizer(.failure(SignInFixtures.canceled)))
        _ = harness.model.requireAgreementBeforeCapture {}

        await #expect(throws: (any Error).self) { try await harness.model.signInBeforeCapture() }

        #expect(harness.authAPI.linkedGuestIDs.isEmpty)
        #expect(harness.agreementAPI.callCount == 0)
        #expect(harness.model.isGuest)
        #expect(harness.model.isCaptureAgreementPresented)
    }

    @Test("붙인 뒤 약관 보내기가 실패하면 → 시트에 남고, 다시 누르면 붙이기 없이 약관만 다시 보낸다")
    func agreementRetryDoesNotLinkAgain() async throws {
        let harness = try await startedGuest(
            agreementAPI: FakeAgreementAPI(.failure(.network(.notConnectedToInternet)), .success(())))
        _ = harness.model.requireAgreementBeforeCapture {}

        await #expect(throws: (any Error).self) { try await harness.model.signInBeforeCapture() }
        #expect(harness.model.isCaptureAgreementPresented)
        #expect(harness.authAPI.linkedGuestIDs.count == 1)

        try await harness.model.signInBeforeCapture()
        #expect(harness.authAPI.linkedGuestIDs.count == 1)
        #expect(harness.agreementAPI.callCount == 2)
        #expect(!harness.model.isCaptureAgreementPresented)
    }
}
