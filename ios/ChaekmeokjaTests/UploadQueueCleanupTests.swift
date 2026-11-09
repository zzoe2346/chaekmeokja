import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
struct UploadQueueCleanupTests {
    @Test(
        "P-CAP-06 V41 다시 찍기로 넣은 사진이 등록 201 → replacesPhotoId 사진의 캐시 파일 없음. 대조군: 등록 전 → 그대로"
    )
    func retakeRegistrationRemovesReplacedCache() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        harness.api.scriptRegister(.success(UploadQueueFixtures.registration(photoId: "ph_old", number: 1)))
        let old = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 3, blurScore: 0.2)
        await harness.queue.trigger()
        await harness.finishUpload(key: old.key, succeeded: true)
        try #require(await harness.item(old.key)?.state == .uploaded)
        let oldFolder = await harness.queue.photoDirectory(key: old.key)
        try #require(await harness.queue.localImage(photoId: "ph_old") != nil)

        let retake = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 3, blurScore: 0.9,
            replacesPhotoId: "ph_old")

        // 대조군: 등록 전
        #expect(UploadCleanupFixtures.hasPhoto(in: oldFolder))
        #expect(await harness.queue.localImage(photoId: "ph_old") != nil)
        harness.api.failRegister(key: retake.key, with: UploadQueueFixtures.offline)
        await harness.queue.trigger()
        #expect(await harness.item(retake.key)?.state == .captured)
        #expect(UploadCleanupFixtures.hasPhoto(in: oldFolder))
        #expect(await harness.queue.localImage(photoId: "ph_old") != nil)

        // 연결 복구 → 등록 201
        harness.api.failRegister(key: retake.key, with: nil)
        harness.api.scriptRegister(.success(UploadQueueFixtures.registration(photoId: "ph_new", number: 2)))
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.last?.idempotencyKey == retake.key)
        #expect(harness.api.registerCalls.last?.request.replacesPhotoId == "ph_old")
        #expect(await harness.item(retake.key)?.photoId == "ph_new")
        #expect(!UploadCleanupFixtures.hasPhoto(in: oldFolder))
        #expect(await harness.queue.localImage(photoId: "ph_old") == nil)
        let retakeFolder = await harness.queue.photoDirectory(key: retake.key)
        #expect(UploadCleanupFixtures.hasPhoto(in: retakeFolder))
    }

    @Test("CAP-05 V43 removeAll()을 captured 1장이 있을 때 부름 → A 폴더 없음, pendingCount 0, 등록 0번")
    func removeAllDeletesUserFolder() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        _ = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        try #require(await harness.queue.pendingCount() == 1)

        await harness.queue.removeAll()

        #expect(!UploadCleanupFixtures.exists(directory.userDirectory(UploadCleanupFixtures.userA)))
        #expect(await harness.queue.pendingCount() == 0)
        await harness.queue.trigger()
        #expect(harness.api.registerCalls.isEmpty)
        #expect(await harness.queue.items().isEmpty)
    }
}
