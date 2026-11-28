import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 취소(SEO-181)가 부르는 `UploadQueue.removeSession(sessionId:)`.
@Suite
struct UploadQueueRemoveSessionTests {
    private static func queue(
        _ directory: UploadQueueDirectory, api: FakePhotoUploadAPI, uploader: RecordingBackgroundUploader
    ) -> UploadQueue {
        UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: api,
            uploader: uploader,
            now: { UploadQueueFixtures.now }
        )
    }

    private static func folder(_ directory: UploadQueueDirectory, _ key: String) -> URL {
        directory.userDirectory().appendingPathComponent(key, isDirectory: true)
    }

    @Test(
        "SEO-181 se_1 사진 captured·registered·put·uploaded와 se_2 put 1장에서 removeSession(se_1) → se_1 네 폴더 없음, pendingCount(se_1) 0, se_1 put의 PUT 멈춤, 다시 열어도 0장, 다시 돌아도 se_1 등록·PUT 0번. 대조군: se_2 폴더와 PUT 그대로"
    )
    func removesEverySessionPhotoAndStopsItsUpload() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        // 처음 연 큐로 사진을 원하는 단계까지 보낸다.
        let seedAPI = FakePhotoUploadAPI()
        let seedUploader = RecordingBackgroundUploader()
        let seed = Self.queue(directory, api: seedAPI, uploader: seedUploader)
        let captured = try await seed.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        seedAPI.failRegister(key: captured.key, with: UploadQueueFixtures.offline)
        let registered = try await seed.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8)
        let put = try await seed.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 3, blurScore: 0.8)
        let uploaded = try await seed.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 4, blurScore: 0.8)
        let other = try await seed.enqueue(
            sessionId: "se_2", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await seed.trigger()
        seedUploader.finish(key: uploaded.key)
        await seed.uploadFinished(key: uploaded.key, succeeded: true)
        // PUT을 맡기기 전에 앱이 꺼진 것처럼
        try UploadQueueFixtures.rewriteState(in: Self.folder(directory, registered.key), to: "registered")

        // 앱을 다시 엶. se_1 put과 se_2 put은 시스템에서 올리는 중.
        let api = FakePhotoUploadAPI()
        api.failRegister(key: captured.key, with: UploadQueueFixtures.offline)
        let uploader = RecordingBackgroundUploader(uploading: [put.key, other.key])
        let queue = Self.queue(directory, api: api, uploader: uploader)
        let states = await queue.items().reduce(into: [String: UploadState]()) { $0[$1.key] = $1.state }
        try #require(states[captured.key] == .captured)
        try #require(states[registered.key] == .registered)
        try #require(states[put.key] == .put)
        try #require(states[uploaded.key] == .uploaded)
        try #require(states[other.key] == .put)
        try #require(await queue.pendingCount(sessionId: "se_1") == 3)

        await queue.removeSession(sessionId: "se_1")

        #expect(await queue.pendingCount(sessionId: "se_1") == 0)
        #expect(await queue.items().filter { $0.sessionId == "se_1" }.isEmpty)
        for key in [captured.key, registered.key, put.key, uploaded.key] {
            #expect(!UploadCleanupFixtures.exists(Self.folder(directory, key)))
        }
        #expect(uploader.cancels.contains(put.key))
        #expect(await !uploader.isUploading(key: put.key))
        let reopened = Self.queue(directory, api: FakePhotoUploadAPI(), uploader: RecordingBackgroundUploader())
        #expect(await reopened.items().filter { $0.sessionId == "se_1" }.isEmpty)

        await queue.trigger()

        #expect(api.registerCalls.filter { $0.sessionId == "se_1" }.isEmpty)
        #expect(!uploader.starts.contains(registered.key))

        // 대조군: se_2
        #expect(await queue.pendingCount(sessionId: "se_2") == 1)
        #expect(await queue.items().first { $0.key == other.key }?.state == .put)
        #expect(UploadCleanupFixtures.hasPhoto(in: Self.folder(directory, other.key)))
        #expect(!uploader.cancels.contains(other.key))
        #expect(await uploader.isUploading(key: other.key))
    }

    @Test(
        "SEO-181 등록 응답을 기다리는 se_1 사진에서 removeSession(se_1) 뒤 등록 201 → 폴더 다시 생기지 않음, PUT 0번, pendingCount(se_1) 0. 대조군: 지우기 전 등록 1번 도착",
        .timeLimit(.minutes(1))
    )
    func registeringPhotoDoesNotComeBack() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let api = FakePhotoUploadAPI()
        let uploader = RecordingBackgroundUploader()
        let queue = Self.queue(directory, api: api, uploader: uploader)
        let gate = UploadGate()
        api.holdRegister(gate)
        let photo = try await queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)

        let run = Task { await queue.trigger() }
        await gate.arrival()
        #expect(api.registerCalls.map(\.idempotencyKey) == [photo.key])

        await queue.removeSession(sessionId: "se_1")
        gate.open()
        await run.value

        #expect(!UploadCleanupFixtures.exists(Self.folder(directory, photo.key)))
        #expect(uploader.starts.isEmpty)
        #expect(await queue.pendingCount(sessionId: "se_1") == 0)
        #expect(await queue.items().isEmpty)
    }
}
