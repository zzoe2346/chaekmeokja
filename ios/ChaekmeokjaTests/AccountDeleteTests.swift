import APIClient
import Foundation
import OSLog
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AccountDeleteTests {
    /// 가짜 API 하나에 붙인 화면 모델과 `onDeleted` 수.
    private static func standalone(
        _ api: FakeAccountDeleteAPI,
        pendingPhotoCount: Int = 0,
        otherTextMaxLength: Int? = nil
    ) -> (AccountDeleteModel, AccountDeleteCounter) {
        let counter = AccountDeleteCounter()
        let model = AccountDeleteModel(
            accountDeleteAPI: api,
            pendingPhotoCount: { pendingPhotoCount },
            otherTextMaxLength: otherTextMaxLength,
            onDeleted: { counter.record() }
        )
        return (model, counter)
    }

    /// "계속" → 확인 → "삭제".
    private static func continueAndDelete(_ model: AccountDeleteModel) async {
        await model.requestDelete()
        await model.confirmDelete()
    }

    /// 이 프로세스가 `since` 뒤로 남긴 앱 로그(subsystem `com.chaekmeokja.app`). "<category>: <글>".
    private static func appLogs(since date: Date) throws -> [String] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(at: store.position(date: date))
        return entries.compactMap { $0 as? OSLogEntryLog }
            .filter { $0.subsystem == "com.chaekmeokja.app" }
            .map { "\($0.category): \($0.composedMessage)" }
    }

    @Test("SET-05 V22 사유 고르지 않고 계속·삭제 → DELETE /me의 reason 없음(nil)")
    func deleteWithoutReasonSendsNoReason() async throws {
        let api = FakeAccountDeleteAPI()
        let (model, counter) = Self.standalone(api)

        #expect(model.reason == nil)
        await model.requestDelete()
        #expect(model.isConfirmPresented)
        await model.confirmDelete()

        #expect(api.reasons == [nil])
        #expect(counter.count == 1)
    }

    @Test(
        """
        SET-05 V23 "개인정보가 걱정돼요" → DeletionReason(code: "privacy") / "기타"에 "  너무 바빠요  " → \
        (code: "other", text: "너무 바빠요") / "기타"에 공백만 → (code: "other")
        """
    )
    func deleteSendsChosenReason() async throws {
        let privacyAPI = FakeAccountDeleteAPI()
        let (privacy, _) = Self.standalone(privacyAPI)
        privacy.select(.privacy)
        await Self.continueAndDelete(privacy)
        #expect(privacyAPI.reasons == [DeletionReason(code: "privacy")])

        let trimmedAPI = FakeAccountDeleteAPI()
        let (trimmed, _) = Self.standalone(trimmedAPI)
        trimmed.select(.other)
        trimmed.setOtherText("  너무 바빠요  ")
        await Self.continueAndDelete(trimmed)
        #expect(trimmedAPI.reasons == [DeletionReason(code: "other", text: "너무 바빠요")])

        let blankAPI = FakeAccountDeleteAPI()
        let (blank, _) = Self.standalone(blankAPI)
        blank.select(.other)
        blank.setOtherText("   ")
        await Self.continueAndDelete(blank)
        #expect(blankAPI.reasons == [DeletionReason(code: "other")])
    }

    @Test("SET-05 V23b \"기타\"에 \"abc\" 입력 뒤 \"개인정보가 걱정돼요\"로 바꾸고 삭제 → (code: \"privacy\"), text 없음")
    func switchingAwayFromOtherDropsText() async throws {
        let api = FakeAccountDeleteAPI()
        let (model, _) = Self.standalone(api)

        model.select(.other)
        model.setOtherText("abc")
        model.select(.privacy)
        await Self.continueAndDelete(model)

        #expect(api.reasons == [DeletionReason(code: "privacy")])
        #expect(api.reasons.first??.text == nil)
    }

    @Test(
        """
        SET-05 V24 deletionReasonMaxLength 5 → 6자째는 들어가지 않음, 카운터 "5 / 5". \
        한글 5자와 이모지 섞인 5자 → 둘 다 5로 셈
        """
    )
    func otherTextStopsAtMaxLength() async throws {
        let (model, _) = Self.standalone(FakeAccountDeleteAPI(), otherTextMaxLength: 5)
        model.select(.other)

        model.setOtherText("가나다라마")
        #expect(model.otherText == "가나다라마")
        #expect(model.otherTextCounter == "5 / 5")
        model.setOtherText("가나다라마바")
        #expect(model.otherText == "가나다라마")
        #expect(model.otherTextCounter == "5 / 5")

        let (emoji, _) = Self.standalone(FakeAccountDeleteAPI(), otherTextMaxLength: 5)
        emoji.select(.other)
        emoji.setOtherText("가👍🏽나👨‍👩‍👧다")
        #expect(emoji.otherText == "가👍🏽나👨‍👩‍👧다")
        #expect(emoji.otherTextCounter == "5 / 5")
        emoji.setOtherText("가👍🏽나👨‍👩‍👧다라")
        #expect(emoji.otherText == "가👍🏽나👨‍👩‍👧다")
        #expect(emoji.otherTextCounter == "5 / 5")

        // app-config의 deletionReasonMaxLength 5가 AppModel에서 만든 화면 모델로 이어진다
        let harness = try await AccountDeleteHarness.make(
            pendingPhotos: 0, config: AccountDeleteFixtures.config(deletionReasonMaxLength: 5))
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let wired = harness.model.makeAccountDeleteModel()
        wired.select(.other)
        #expect(wired.otherTextCounter == "0 / 5")
        wired.setOtherText("가나다라마바")
        #expect(wired.otherText == "가나다라마")
        #expect(wired.otherTextCounter == "5 / 5")
    }

    @Test(
        """
        SET-05 V25 큐에 안 올라간 사진 3장 → 확인 본문 끝 "올리지 않은 사진 3장도 지워져요." / 0장 → 그 문장 없음
        """
    )
    func confirmMessageCountsPendingPhotos() async throws {
        let (three, _) = Self.standalone(FakeAccountDeleteAPI(), pendingPhotoCount: 3)
        await three.requestDelete()
        #expect(three.isConfirmPresented)
        #expect(
            [
                "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요. 올리지 않은 사진 3장도 지워져요.",
                "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요. 올리지 않은 사진 3장도 지워져요",
            ].contains(three.confirmMessage)
        )

        let (zero, _) = Self.standalone(FakeAccountDeleteAPI(), pendingPhotoCount: 0)
        await zero.requestDelete()
        #expect(zero.isConfirmPresented)
        #expect(
            [
                "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요.",
                "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요",
            ].contains(zero.confirmMessage))
        #expect(!zero.confirmMessage.contains("올리지 않은 사진"))
    }

    @Test(
        """
        SET-05 V26 큐에 안 올라간 사진 3장, 202 → 토큰 없음, 큐 0장, 서재 캐시 없음, 둔 agreements 없음, \
        원격 알림 해제 1번, .signIn. POST /auth/logout 0번, 기기 해제 0번
        """
    )
    func acceptedDeletionClearsDevice() async throws {
        let harness = try await AccountDeleteHarness.make()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 3)
        try #require(harness.remainingPhotoCount == 3)
        await harness.fillLibraryCache()
        try #require(FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        try #require(harness.configStore.loadConfirmedAgreements() != nil)
        let model = harness.model.makeAccountDeleteModel()

        model.select(.privacy)
        await model.requestDelete()
        #expect(model.confirmMessage.contains("올리지 않은 사진 3장도 지워져요"))
        await model.confirmDelete()
        await harness.settle()

        #expect(harness.deleteAPI.reasons == [DeletionReason(code: "privacy")])
        #expect(harness.deleteAPI.discardCount == 1)
        #expect(harness.tokenStore.load() == nil)
        #expect(harness.remainingPhotoCount == 0)
        if let after = harness.model.uploadQueue {
            #expect(await after.pendingCount() == 0)
        }
        #expect(!FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        #expect(harness.cache.load(userID: LibraryFixtures.userA) == nil)
        #expect(harness.configStore.loadConfirmedAgreements() == nil)
        #expect(harness.registerer.unregisterCount == 1)
        #expect(harness.model.state == .signIn)
        #expect(harness.authAPI.logoutCallCount == 0)
        #expect(harness.unregisterAPI.calls.isEmpty)
    }

    @Test(
        """
        SET-05 V27 연결 실패 / 500 → .main 그대로, 띠 "계정을 지우지 못했어요. 다시 해 주세요", 고른 사유 그대로, \
        토큰 그대로, 큐 3장 그대로 / 422 → 서버 message
        """
    )
    func failedDeletionStaysOnReasonScreen() async throws {
        for failure in [AccountDeleteFixtures.offline, AccountDeleteFixtures.serverError] {
            let harness = try await AccountDeleteHarness.make(deleteResults: [.failure(failure)])
            defer { harness.tearDown() }
            await harness.model.start()
            try #require(harness.model.state == .main)
            let model = harness.model.makeAccountDeleteModel()

            model.select(.hardToUse)
            await model.requestDelete()
            await model.confirmDelete()
            await harness.settle()

            #expect(harness.deleteAPI.reasons == [DeletionReason(code: "hard_to_use")])
            #expect(harness.model.state == .main)
            #expect(!model.isConfirmPresented)
            #expect(!model.isDeleting)
            #expect(model.banner == "계정을 지우지 못했어요. 다시 해 주세요")
            #expect(model.reason == .hardToUse)
            #expect(harness.tokenStore.load() == LaunchFixtures.tokens)
            #expect(harness.deleteAPI.discardCount == 0)
            let queue = try #require(harness.model.uploadQueue)
            #expect(await queue.pendingCount() == 3)
            #expect(harness.remainingPhotoCount == 3)
            #expect(harness.registerer.unregisterCount == 0)
        }

        // 422 → 서버 message
        let harness = try await AccountDeleteHarness.make(
            deleteResults: [.failure(AccountDeleteFixtures.validation)])
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let model = harness.model.makeAccountDeleteModel()

        model.select(.other)
        model.setOtherText("abc")
        await model.requestDelete()
        await model.confirmDelete()
        await harness.settle()

        #expect(model.banner == "사유가 너무 길어요")
        #expect(model.reason == .other)
        #expect(model.otherText == "abc")
        #expect(harness.model.state == .main)
        #expect(harness.tokenStore.load() == LaunchFixtures.tokens)
        #expect(harness.remainingPhotoCount == 3)
    }

    @Test("SET-05 V28 DELETE /me가 APIError.loggedOut → V26과 같은 정리, .signIn")
    func loggedOutDeletionCountsAsDeleted() async throws {
        let harness = try await AccountDeleteHarness.make(deleteResults: [.failure(.loggedOut)])
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        try #require(harness.remainingPhotoCount == 3)
        await harness.fillLibraryCache()
        try #require(FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        try #require(harness.configStore.loadConfirmedAgreements() != nil)
        let model = harness.model.makeAccountDeleteModel()

        await model.requestDelete()
        await model.confirmDelete()
        await harness.settle()

        #expect(harness.deleteAPI.reasons == [nil])
        #expect(harness.tokenStore.load() == nil)
        #expect(harness.remainingPhotoCount == 0)
        if let after = harness.model.uploadQueue {
            #expect(await after.pendingCount() == 0)
        }
        #expect(!FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        #expect(harness.cache.load(userID: LibraryFixtures.userA) == nil)
        #expect(harness.configStore.loadConfirmedAgreements() == nil)
        #expect(harness.registerer.unregisterCount == 1)
        #expect(harness.model.state == .signIn)
        #expect(harness.authAPI.logoutCallCount == 0)
        #expect(harness.unregisterAPI.calls.isEmpty)
    }

    @Test("SET-05 V29 응답 전 \"삭제\"를 두 번 → DELETE /me 1번. 확인 화면에서 취소 → 0번")
    func secondDeleteWhileRunningIsIgnored() async throws {
        let gate = UploadGate()
        let api = FakeAccountDeleteAPI(gate: gate)
        let (model, counter) = Self.standalone(api)
        await model.requestDelete()
        try #require(model.isConfirmPresented)

        let first = Task { await model.confirmDelete() }
        try #require(await UploadCleanupWaiting.until { api.reasons.count == 1 })
        #expect(model.isDeleting)
        let second = Task { await model.confirmDelete() }
        for _ in 0..<200 {
            await Task.yield()
        }
        #expect(api.reasons.count == 1)

        gate.open()
        await first.value
        await second.value

        #expect(api.reasons.count == 1)
        #expect(counter.count == 1)

        // 확인 화면에서 취소 → 0번
        let cancelAPI = FakeAccountDeleteAPI()
        let (cancelled, cancelCounter) = Self.standalone(cancelAPI)
        await cancelled.requestDelete()
        #expect(cancelled.isConfirmPresented)
        cancelled.cancelDelete()
        for _ in 0..<200 {
            await Task.yield()
        }

        #expect(!cancelled.isConfirmPresented)
        #expect(cancelAPI.reasons.isEmpty)
        #expect(cancelCounter.count == 0)
    }

    @Test(
        """
        SET-05 V30 사유 글 "너무 바빠요"로 삭제 202·500·422 각각 → 캡처한 로그와 받은 오류, banner, \
        넘긴 DeletionReason의 String(describing:)에 "너무 바빠요" 없음. 대조군: 가짜가 받은 reason.text에는 있음
        """
    )
    func reasonTextStaysOutOfLogsAndDescriptions() async throws {
        let startedAt = Date().addingTimeInterval(-1)
        let secret = "너무 바빠요"
        var texts: [String] = []
        let results: [Result<Void, APIError>] = [
            .success(()),
            .failure(AccountDeleteFixtures.serverError),
            .failure(AccountDeleteFixtures.validation),
        ]

        for result in results {
            let harness = try await AccountDeleteHarness.make(deleteResults: [result], pendingPhotos: 0)
            defer { harness.tearDown() }
            await harness.model.start()
            try #require(harness.model.state == .main)
            let model = harness.model.makeAccountDeleteModel()

            model.select(.other)
            model.setOtherText(secret)
            await model.requestDelete()
            await model.confirmDelete()
            await harness.settle()

            // 대조군: 요청에는 사유 글이 있다
            let sent = try #require(harness.deleteAPI.reasons.first ?? nil)
            #expect(sent.text == secret)

            texts.append(String(describing: sent))
            texts.append(String(describing: model.banner))
            if case .failure(let error) = result {
                texts.append(String(describing: error))
            }
        }

        #expect(texts.filter { $0.contains(secret) } == [])

        try await Task.sleep(for: .milliseconds(200))
        let logs = try Self.appLogs(since: startedAt)
        #expect(logs.filter { $0.contains(secret) } == [])
    }
}
