import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 중 화면(S05)의 "이 독서 취소"(SEO-181). 동작은 화면 모델과 기기 큐로 본다.
@MainActor
@Suite
struct ReadingCancelTests {
    @Test(
        "SEO-181 사진 0장에서 이 독서 취소 → 확인 없이 POST /sessions/se_1/cancel 1번, 세션 화면 닫힘 / 사진 2장 → 확인 알림 \"찍은 사진 2장도 함께 지워져요\"만, POST 0번, 닫히지 않음"
    )
    func noPhotosCancelsAtOnceElseAsks() async throws {
        // 사진 0장
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = ReadingCancelHarness(
            serverPhotoCount: 0, cancelAPI: FakeSessionCancelAPI(.success(())), directory: emptyDirectory)
        await empty.model.onAppear()
        try #require(empty.model.photoCount == 0)

        await empty.model.cancelTapped()

        #expect(empty.model.showsCancelConfirm == false)
        #expect(empty.cancelAPI.calls == ["se_1"])
        #expect(empty.cancels.cancelledCount == 1)

        // 사진 2장(서버에 등록된 것)
        let twoDirectory = UploadQueueDirectory()
        defer { twoDirectory.tearDown() }
        let two = ReadingCancelHarness(
            serverPhotoCount: 2, cancelAPI: FakeSessionCancelAPI(.success(())), directory: twoDirectory)
        await two.model.onAppear()
        try #require(two.model.photoCount == 2)

        await two.model.cancelTapped()

        #expect(two.model.showsCancelConfirm == true)
        #expect(two.model.cancelConfirmMessage == "찍은 사진 2장도 함께 지워져요")
        #expect(two.cancelAPI.calls.isEmpty)
        #expect(two.cancels.cancelledCount == 0)
    }

    @Test(
        "SEO-181 서버 0장, 기기에만 있는 사진 1장에서 이 독서 취소 → 확인 알림 \"찍은 사진 1장도 함께 지워져요\", POST 0번"
    )
    func localOnlyPhotoAlsoAsks() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReadingCancelHarness(
            serverPhotoCount: 0, cancelAPI: FakeSessionCancelAPI(.success(())), directory: directory)
        try await harness.enqueuePhoto()
        await harness.model.onAppear()
        try #require(harness.model.photoCount == 1)

        await harness.model.cancelTapped()

        #expect(harness.model.showsCancelConfirm == true)
        #expect(harness.model.cancelConfirmMessage == "찍은 사진 1장도 함께 지워져요")
        #expect(harness.cancelAPI.calls.isEmpty)
        #expect(harness.cancels.cancelledCount == 0)
    }

    @Test(
        "SEO-181 사진 2장 확인 알림에서 계속 읽기 → 알림 닫힘, POST 0번, 닫히지 않음, 사진 2장과 큐 1장 그대로. 대조군: 다시 열고 취소하고 지우기 → POST 1번, 닫힘"
    )
    func keepReadingChangesNothing() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReadingCancelHarness(
            serverPhotoCount: 1, cancelAPI: FakeSessionCancelAPI(.success(())), directory: directory)
        let local = try await harness.enqueuePhoto(shotOrder: 2)
        await harness.model.onAppear()
        try #require(harness.model.photoCount == 2)

        await harness.model.cancelTapped()
        try #require(harness.model.showsCancelConfirm)
        harness.model.keepReading()

        #expect(harness.model.showsCancelConfirm == false)
        #expect(harness.cancelAPI.calls.isEmpty)
        #expect(harness.cancels.cancelledCount == 0)
        #expect(harness.model.session != nil)
        #expect(harness.model.photoCount == 2)
        #expect(await harness.queue.pendingCount(sessionId: "se_1") == 1)
        #expect(UploadCleanupFixtures.hasPhoto(in: harness.folder(local.key)))

        // 대조군: 다시 열고 취소하고 지우기
        await harness.model.cancelTapped()
        try #require(harness.model.showsCancelConfirm)
        await harness.model.confirmCancel()

        #expect(harness.cancelAPI.calls == ["se_1"])
        #expect(harness.cancels.cancelledCount == 1)
    }

    @Test(
        "SEO-181 이 세션 사진 captured·put·uploaded와 다른 세션 사진 1장에서 취소 204 → 닫힘, pendingCount(se_1) 0, 세 폴더 없음, put의 PUT 멈춤, 다시 열어도 se_1 0장. 대조군: se_2 사진 그대로, 다시 돌아도 se_1 등록 0번"
    )
    func successRemovesSessionPhotosOnly() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReadingCancelHarness(
            serverPhotoCount: 2, cancelAPI: FakeSessionCancelAPI(.success(())), directory: directory)
        let captured = try await harness.enqueuePhoto(shotOrder: 1)
        let put = try await harness.enqueuePhoto(shotOrder: 2, staysCaptured: false)
        let uploaded = try await harness.enqueuePhoto(shotOrder: 3, staysCaptured: false)
        let other = try await harness.enqueuePhoto(sessionId: "se_2", shotOrder: 1)
        await harness.queue.trigger()
        harness.uploader.finish(key: uploaded.key)
        await harness.queue.uploadFinished(key: uploaded.key, succeeded: true)
        let states = await harness.queue.items().reduce(into: [String: UploadState]()) { $0[$1.key] = $1.state }
        try #require(states[captured.key] == .captured)
        try #require(states[put.key] == .put)
        try #require(states[uploaded.key] == .uploaded)
        try #require(states[other.key] == .captured)
        try #require(await harness.uploader.isUploading(key: put.key))
        await harness.model.onAppear()

        await harness.model.cancelTapped()
        try #require(harness.model.showsCancelConfirm)
        await harness.model.confirmCancel()

        #expect(harness.cancelAPI.calls == ["se_1"])
        #expect(harness.cancels.cancelledCount == 1)
        #expect(await harness.queue.pendingCount(sessionId: "se_1") == 0)
        #expect(await harness.queue.items().filter { $0.sessionId == "se_1" }.isEmpty)
        #expect(!UploadCleanupFixtures.exists(harness.folder(captured.key)))
        #expect(!UploadCleanupFixtures.exists(harness.folder(put.key)))
        #expect(!UploadCleanupFixtures.exists(harness.folder(uploaded.key)))
        #expect(harness.uploader.cancels.contains(put.key))
        #expect(await !harness.uploader.isUploading(key: put.key))
        let reopened = harness.reopenedQueue()
        #expect(await reopened.pendingCount(sessionId: "se_1") == 0)
        #expect(await reopened.items().filter { $0.sessionId == "se_1" }.isEmpty)

        // 대조군: 다른 세션 사진은 그대로
        #expect(await harness.queue.pendingCount(sessionId: "se_2") == 1)
        #expect(UploadCleanupFixtures.hasPhoto(in: harness.folder(other.key)))
        #expect(!harness.uploader.cancels.contains(other.key))
        #expect(await reopened.pendingCount(sessionId: "se_2") == 1)
        let se1Registers = harness.photoAPI.registerCalls.filter { $0.sessionId == "se_1" }.count
        await harness.queue.trigger()
        #expect(harness.photoAPI.registerCalls.filter { $0.sessionId == "se_1" }.count == se1Registers)
        #expect(harness.photoAPI.registerCalls.last?.sessionId == "se_2")
    }

    @Test(
        "SEO-181 취소 응답 404 → 성공처럼 닫힘(onCancelled 1번, onNotFound 0번), 오류 알림 없음, pendingCount(se_1) 0"
    )
    func notFoundClosesLikeSuccess() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReadingCancelHarness(
            serverPhotoCount: 0, cancelAPI: FakeSessionCancelAPI(.failure(ReadingFixtures.notFound)),
            directory: directory)
        try await harness.enqueuePhoto()
        await harness.model.onAppear()

        await harness.model.cancelTapped()
        try #require(harness.model.showsCancelConfirm)
        await harness.model.confirmCancel()

        #expect(harness.cancelAPI.calls == ["se_1"])
        #expect(harness.cancels.cancelledCount == 1)
        #expect(harness.exits.notFoundCount == 0)
        #expect(harness.exits.routes.isEmpty)
        #expect(harness.model.cancelErrorMessage == nil)
        #expect(await harness.queue.pendingCount(sessionId: "se_1") == 0)
    }

    @Test(
        "SEO-181 취소가 네트워크 오류 → 닫히지 않음, 오류 알림 뜸, 화면과 큐 1장 그대로, 알림 닫힘. 대조군: 다시 취소해 204 → 닫힘, pendingCount(se_1) 0"
    )
    func networkErrorKeepsScreen() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let cancelAPI = FakeSessionCancelAPI(.failure(ReadingFixtures.offline))
        let harness = ReadingCancelHarness(serverPhotoCount: 0, cancelAPI: cancelAPI, directory: directory)
        let local = try await harness.enqueuePhoto()
        await harness.model.onAppear()
        cancelAPI.script(.success(()))

        await harness.model.cancelTapped()
        try #require(harness.model.showsCancelConfirm)
        await harness.model.confirmCancel()

        #expect(harness.cancelAPI.calls == ["se_1"])
        #expect(harness.cancels.cancelledCount == 0)
        #expect(harness.exits.notFoundCount == 0)
        #expect(harness.exits.routes.isEmpty)
        #expect(harness.model.cancelErrorMessage != nil)
        #expect(harness.model.isCancelling == false)
        #expect(harness.model.session != nil)
        #expect(harness.model.photoCount == 1)
        #expect(await harness.queue.pendingCount(sessionId: "se_1") == 1)
        #expect(UploadCleanupFixtures.hasPhoto(in: harness.folder(local.key)))

        harness.model.dismissCancelError()
        #expect(harness.model.cancelErrorMessage == nil)

        // 대조군: 다시 취소해 204
        await harness.model.cancelTapped()
        try #require(harness.model.showsCancelConfirm)
        await harness.model.confirmCancel()

        #expect(harness.cancelAPI.calls == ["se_1", "se_1"])
        #expect(harness.cancels.cancelledCount == 1)
        #expect(harness.model.cancelErrorMessage == nil)
        #expect(await harness.queue.pendingCount(sessionId: "se_1") == 0)
    }

    @Test(
        "SEO-181 응답 전에 이 독서 취소·취소하고 지우기를 또 누름 → POST …/cancel 1번, 닫힘 1번. 대조군: 응답 전 isCancelling true, 뒤 false",
        .timeLimit(.minutes(1))
    )
    func secondTapBeforeReplyIsIgnored() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let cancelAPI = FakeSessionCancelAPI(.success(()))
        let gate = UploadGate()
        cancelAPI.holdCancel(gate)
        let harness = ReadingCancelHarness(serverPhotoCount: 0, cancelAPI: cancelAPI, directory: directory)
        await harness.model.onAppear()

        let first = Task { await harness.model.cancelTapped() }
        await gate.arrival()
        #expect(harness.model.isCancelling)
        await harness.model.cancelTapped()
        await harness.model.confirmCancel()
        gate.open()
        await first.value

        #expect(harness.cancelAPI.calls == ["se_1"])
        #expect(harness.cancels.cancelledCount == 1)
        #expect(harness.model.isCancelling == false)
    }
}
