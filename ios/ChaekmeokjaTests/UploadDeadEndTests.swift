import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 갈 곳 없는 사진을 큐에서 지우기(spec "등록 응답 처리", 완료 통보).
@Suite
struct UploadDeadEndTests {
    @Test(
        "CAP-05 V34 등록 409 SESSION_CLOSED / 404 / 409 INVALID_STATE / 413 / 422 → 큐에서 지워짐, 폴더 없음, 다시 시도 0번. 대조군: 500 → captured에 머묾"
    )
    func deadEndRegistrationDropsPhoto() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let deadEnds: [APIError] = [
            .server(status: 409, code: "SESSION_CLOSED", message: "끝난 세션이에요"),
            .server(status: 404, code: "NOT_FOUND", message: "찾지 못했어요"),
            .server(status: 409, code: "INVALID_STATE", message: "다시 불러와 주세요"),
            .server(status: 413, code: "PHOTO_TOO_LARGE", message: "사진이 너무 커요"),
            .server(status: 422, code: "VALIDATION_FAILED", message: "값을 확인해 주세요"),
        ]
        var dropped: [PhotoMeta] = []
        for (index, error) in deadEnds.enumerated() {
            let meta = try await harness.queue.enqueue(
                sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: index + 1, blurScore: 0.8)
            harness.api.failRegister(key: meta.key, with: error)
            dropped.append(meta)
        }
        let kept = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 6, blurScore: 0.8)
        harness.api.failRegister(key: kept.key, with: UploadQueueFixtures.serverError)

        await harness.queue.trigger()
        // 다시 도는 때(앞으로 옴)
        await harness.queue.trigger()

        for meta in dropped {
            #expect(harness.api.registerCalls.filter { $0.idempotencyKey == meta.key }.count == 1)
            #expect(await harness.item(meta.key) == nil)
            let folder = await harness.queue.photoDirectory(key: meta.key)
            #expect(!Self.exists(folder))
        }
        #expect(harness.uploader.starts.isEmpty)

        // 대조군: 500
        #expect(harness.api.registerCalls.filter { $0.idempotencyKey == kept.key }.count == 2)
        #expect(await harness.item(kept.key)?.state == .captured)
        let keptFolder = await harness.queue.photoDirectory(key: kept.key)
        #expect(Self.hasPhoto(in: keptFolder))
        #expect(await harness.queue.pendingCount() == 1)
    }

    @Test(
        "CAP-05 V69 완료 통보 409 INVALID_STATE / 404 → 큐에서 지워짐, 폴더 없음, 다시 시도 0번. 대조군: 409 UPLOAD_NOT_FOUND → 같은 키로 등록 1번"
    )
    func deadEndUploadedDropsPhoto() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let deadEnds: [APIError] = [
            .server(status: 409, code: "INVALID_STATE", message: "다시 불러와 주세요"),
            .server(status: 404, code: "NOT_FOUND", message: "찾지 못했어요"),
        ]
        var dropped: [(meta: PhotoMeta, photoId: String)] = []
        for (index, error) in deadEnds.enumerated() {
            let meta = try await harness.queue.enqueue(
                sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: index + 1, blurScore: 0.8)
            await harness.queue.trigger()
            let photoId = try #require(await harness.item(meta.key)?.photoId)
            harness.api.scriptUploaded(.failure(error))
            await harness.finishUpload(key: meta.key, succeeded: true)
            dropped.append((meta, photoId))
        }

        // 다시 도는 때(앞으로 옴)
        await harness.queue.trigger()

        for (meta, photoId) in dropped {
            #expect(harness.api.registerCalls.filter { $0.idempotencyKey == meta.key }.count == 1)
            #expect(harness.api.uploadedCalls.filter { $0 == photoId }.count == 1)
            #expect(await harness.item(meta.key) == nil)
            let folder = await harness.queue.photoDirectory(key: meta.key)
            #expect(!Self.exists(folder))
        }

        // 대조군: 409 UPLOAD_NOT_FOUND
        let control = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 3, blurScore: 0.8)
        await harness.queue.trigger()
        harness.api.scriptUploaded(.failure(UploadQueueFixtures.uploadNotFound))
        await harness.finishUpload(key: control.key, succeeded: true)

        #expect(harness.api.registerCalls.filter { $0.idempotencyKey == control.key }.count == 2)
        #expect(await harness.item(control.key) != nil)
        let controlFolder = await harness.queue.photoDirectory(key: control.key)
        #expect(Self.hasPhoto(in: controlFolder))
    }

    private static func hasPhoto(in directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("photo.jpg").path)
    }

    private static func exists(_ directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.path)
    }
}
