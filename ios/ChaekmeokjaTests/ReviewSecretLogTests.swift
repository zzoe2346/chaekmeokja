import APIClient
import Foundation
import OSLog
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewSecretLogTests {
    private static let sentenceTexts = ["표시한 문장 3-4", "표시한 문장 7-7", "추천 문장 5"]
    private static let manualText = "직접 입력 글 65"
    private static let signatureParts = ["X-Amz-Signature", "sig1"]
    private static let tokenParts = ["Bearer ", "access-v65-token", "refresh-v65-token"]

    private static var secrets: [String] {
        sentenceTexts + [manualText] + signatureParts + tokenParts
    }

    /// 글자 하나에 비밀 값이 들어 있으면 그 값을 돌려준다.
    private static func leaked(in texts: [String]) -> [String] {
        secrets.filter { secret in texts.contains { $0.contains(secret) } }
    }

    /// 이 프로세스가 `since` 뒤로 남긴 앱 로그(subsystem `com.chaekmeokja.app`). "<category>: <글>".
    private static func appLogs(since date: Date) throws -> [String] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(at: store.position(date: date))
        return entries.compactMap { $0 as? OSLogEntryLog }
            .filter { $0.subsystem == "com.chaekmeokja.app" }
            .map { "\($0.category): \($0.composedMessage)" }
    }

    @Test(
        "CAP-04 V65 V29·V34·V58 시나리오 뒤 큐와 화면 모델의 로그·오류 값 String(describing:) → 문장 본문, 직접 입력 글, uploadUrl 서명 쿼리, 토큰을 포함하지 않는다. 대조군: V34 뒤 로그에 SESSION_CLOSED는 있다"
    )
    func queueAndReviewValuesHaveNoSecrets() async throws {
        let startedAt = Date().addingTimeInterval(-1)
        var texts: [String] = []
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)

        // V29: 등록(서명 주소) → PUT → 완료 통보
        let registration = UploadQueueFixtures.registration(photoId: "ph_v65", number: 1)
        try #require(registration.uploadUrl.absoluteString.contains("X-Amz-Signature=sig1"))
        upload.api.scriptRegister(.success(registration))
        let uploaded = try await upload.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await upload.queue.trigger()
        let registered = try #require(await upload.item(uploaded.key))
        try #require(registered.state == .put)
        texts.append(String(describing: registered))
        texts.append(String(describing: registration))
        texts.append(String(describing: upload.queue))
        await upload.finishUpload(key: uploaded.key, succeeded: true)
        try #require(await upload.item(uploaded.key)?.state == .uploaded)

        // V34: 등록 409 SESSION_CLOSED → 큐에서 지워짐
        let closed = try await upload.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8)
        upload.api.failRegister(key: closed.key, with: ReviewSaveFixtures.sessionClosed)
        await upload.queue.trigger()
        try #require(await upload.item(closed.key) == nil)
        texts.append(String(describing: ReviewSaveFixtures.sessionClosed))
        for meta in await upload.queue.items() {
            texts.append(String(describing: meta))
        }

        // V58: 문장과 직접 입력을 고르고 마치기
        let photo = ReviewSaveFixtures.readyPhoto("ph_v65", shotOrder: 1)
        let fetched = ReviewSaveFixtures.fresh(sessionId: "se_1", [photo])
        let saveAPI = FakeReviewSaveAPI()
        let harness = ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(fetched),
            saveAPI: saveAPI,
            upload: upload,
            config: ReviewSaveFixtures.manualConfig
        )
        let model = harness.model
        await model.onAppear()
        model.addManualText(Self.manualText)
        try #require(model.selection(photoId: "ph_v65")?.manualTexts == [Self.manualText])
        await model.complete()
        try #require(harness.routes.routes == [.summary(sessionId: "se_1")])
        let sent = try #require(saveAPI.saveCalls.first?.draft)
        try #require(sent.manualTexts == [Self.manualText])

        let review = ReviewFixtures.review([photo], pollAfterMs: nil)
        let draft = ReviewDraft(
            selections: [ReviewSaveFixtures.range(3, 4)], manualTexts: [Self.manualText], skipped: false,
            updatedAt: ReviewFixtures.start)
        texts.append(String(describing: model))
        texts.append(String(describing: model.message))
        texts.append(String(describing: model.current))
        texts.append(String(describing: review))
        texts.append(String(describing: photo))
        texts.append(String(describing: draft))
        texts.append(String(describing: sent))
        texts.append(String(describing: ReviewSaveFixtures.offline))
        texts.append(String(describing: ReviewSaveFixtures.idempotencyInProgress))
        texts.append(String(describing: upload.queue))

        #expect(Self.leaked(in: texts) == [])

        // 로그: 비밀 값 없음. 대조군: V34 뒤 큐 로그에 에러 코드 SESSION_CLOSED
        var logs: [String] = []
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        repeat {
            logs = try Self.appLogs(since: startedAt)
            if logs.contains(where: { $0.hasPrefix("upload:") && $0.contains("SESSION_CLOSED") }) { break }
            try await Task.sleep(for: .milliseconds(20))
        } while clock.now < deadline

        #expect(logs.contains { $0.hasPrefix("upload:") && $0.contains("SESSION_CLOSED") })
        #expect(Self.leaked(in: logs) == [])
    }
}
