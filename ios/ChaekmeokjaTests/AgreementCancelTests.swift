import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 동의 화면 "취소"(AUTH-04, `2026-11-16-ios-qa13-start`). 취소는 `AppModel.logout()`을 그대로 부른다.
@Suite
@MainActor
struct AgreementCancelTests {
    @Test(
        "AUTH-04 V11 동의 화면에서 cancel(), 안 올라간 사진 0장 → POST /auth/logout 1번, 토큰 지워짐, .signIn. 대조군: cancel()을 부르지 않음 → .agreement, POST /auth/logout 0번"
    )
    func cancelLogsOutToSignIn() async throws {
        let harness = AgreementCancelHarness()
        defer { harness.tearDown() }
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 0)

        // 대조군: 부르지 않음
        await harness.settle()
        #expect(harness.model.state == .agreement)
        #expect(harness.authAPI.logoutCallCount == 0)
        #expect(harness.tokenStore.load() == LaunchFixtures.tokens)

        await screen.cancel()

        #expect(harness.authAPI.logoutCallCount == 1)
        #expect(harness.tokenStore.load() == nil)
        #expect(harness.model.state == .signIn)
    }

    @Test(
        "AUTH-04 V12 안 올라간 사진 2장, cancel() → .agreement 그대로, POST /auth/logout 0번, 토큰 남음, 막힌 수 2, 문구 \"사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요\" / 알림 닫기 → 막힌 수 nil. 대조군: 사진이 다 올라간 뒤 cancel() → .signIn"
    )
    func pendingPhotosBlockCancel() async throws {
        let photoRoot = UploadQueueDirectory()
        let seeder = PhotoSeeder(root: photoRoot.url, userId: LibraryFixtures.userA, start: Date())
        let first = try await seeder.captured(at: Date())
        let second = try await seeder.captured(at: Date())
        let photoAPI = FakePhotoUploadAPI()
        photoAPI.failRegister(key: first.key, with: UploadQueueFixtures.offline)
        photoAPI.failRegister(key: second.key, with: UploadQueueFixtures.offline)
        let harness = AgreementCancelHarness(photoRoot: photoRoot, photoAPI: photoAPI)
        defer { harness.tearDown() }
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 2)
        #expect(screen.logoutBlockedCount == nil)

        await screen.cancel()
        await harness.settle()

        #expect(harness.model.state == .agreement)
        #expect(harness.authAPI.logoutCallCount == 0)
        #expect(harness.tokenStore.load() == LaunchFixtures.tokens)
        #expect(screen.logoutBlockedCount == 2)
        #expect(screen.logoutBlockedMessage == "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요")

        screen.dismissLogoutBlocked()
        #expect(screen.logoutBlockedCount == nil)

        // 대조군: 사진이 다 올라간 뒤
        try #require(await harness.uploadAll(keys: [first.key, second.key]))
        try #require(await queue.pendingCount() == 0)

        await screen.cancel()

        #expect(harness.authAPI.logoutCallCount == 1)
        #expect(harness.tokenStore.load() == nil)
        #expect(harness.model.state == .signIn)
    }

    @Test(
        "AUTH-04 V13 시작하기를 보내는 중(POST /me/agreements가 아직 답하지 않음) → canCancel false, cancel()을 불러도 POST /auth/logout 0번 / 답(200) 뒤 → .main / 422로 끝난 뒤 → canCancel true. 대조군: 보내지 않은 처음 → canCancel true"
    )
    func cannotCancelWhileSubmitting() async throws {
        let gate = UploadGate()
        let harness = AgreementCancelHarness(agreementAPI: HeldAgreementAPI(.success(()), gate: gate))
        defer { harness.tearDown() }
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        // 대조군: 보내지 않은 처음
        #expect(screen.canCancel == true)

        screen.termsAgreed = true
        screen.privacyAgreed = true
        try #require(screen.canStart)
        let sending = Task { await screen.start() }
        try #require(await UploadCleanupWaiting.until { harness.agreementAPI.callCount == 1 })
        try #require(screen.isSubmitting)

        #expect(screen.canCancel == false)
        await screen.cancel()
        await harness.settle()
        #expect(harness.authAPI.logoutCallCount == 0)

        gate.open()
        await sending.value

        #expect(harness.model.state == .main)
        #expect(harness.authAPI.logoutCallCount == 0)

        // 422로 끝남
        let rejectGate = UploadGate()
        let rejected = AgreementCancelHarness(
            agreementAPI: HeldAgreementAPI(.failure(AgreementFixtures.versionMismatch), gate: rejectGate)
        )
        defer { rejected.tearDown() }
        let rejectedScreen = await rejected.openToAgreement()
        try #require(rejected.model.state == .agreement)

        rejectedScreen.termsAgreed = true
        rejectedScreen.privacyAgreed = true
        let rejectedSending = Task { await rejectedScreen.start() }
        try #require(await UploadCleanupWaiting.until { rejected.agreementAPI.callCount == 1 })
        #expect(rejectedScreen.canCancel == false)

        rejectGate.open()
        await rejectedSending.value

        #expect(rejected.model.state == .agreement)
        #expect(rejectedScreen.canCancel == true)
        #expect(rejected.authAPI.logoutCallCount == 0)
    }

    @Test(
        "AUTH-04 V14 취소가 도는 중(POST /auth/logout이 아직 답하지 않음) → canStart false, 시작하기를 불러도 POST /me/agreements 0번 / 그사이 cancel()을 한 번 더 → POST /auth/logout 합 1번, 막힌 수 nil, .agreement 그대로"
    )
    func cannotStartWhileCancelling() async throws {
        let gate = UploadGate()
        let harness = AgreementCancelHarness(logoutGate: gate)
        defer { harness.tearDown() }
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        screen.termsAgreed = true
        screen.privacyAgreed = true
        try #require(screen.canStart)

        let cancelling = Task { await screen.cancel() }
        try #require(await UploadCleanupWaiting.until { harness.authAPI.logoutCallCount == 1 })
        try #require(screen.isCancelling)

        #expect(screen.canStart == false)
        await screen.start()
        await harness.settle()
        #expect(harness.agreementAPI.callCount == 0)

        // 그사이 한 번 더
        await screen.cancel()
        await harness.settle()

        #expect(harness.authAPI.logoutCallCount == 1)
        #expect(screen.logoutBlockedCount == nil)
        #expect(harness.model.state == .agreement)
        #expect(screen.canStart == false)

        gate.open()
        await cancelling.value

        #expect(harness.authAPI.logoutCallCount == 1)
        #expect(harness.agreementAPI.callCount == 0)
        #expect(harness.model.state == .signIn)
    }
}
