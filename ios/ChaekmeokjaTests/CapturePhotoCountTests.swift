import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// S05 사진 수와 촬영 확정(SES-02, CAP-04).
@MainActor
@Suite
struct CapturePhotoCountTests {
    @Test(
        "SES-02 V14 서버 photoCount 2, 이 세션 큐에 미등록 1장, 다른 세션 큐에 미등록 1장 → 사진 3장. 촬영 확정 1번 → 사진 4장"
    )
    func photoCountAddsUnregisteredOfThisSession() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReadingCaptureHarness(directory: directory, serverPhotoCount: 2)
        try await harness.enqueuePhoto(shotOrder: 3)
        try await harness.enqueuePhoto(sessionId: "se_other", shotOrder: 1)

        await harness.model.onAppear()

        #expect(harness.model.photoCountText == "사진 3장")
        #expect(harness.model.photoCount == 3)

        let capture = try await harness.openedCamera()
        await capture.shutter(CaptureFixtures.raw)
        #expect(capture.card == .thumbnail)
        await capture.close()

        #expect(harness.model.capture == nil)
        #expect(harness.model.photoCountText == "사진 4장")
        #expect(harness.model.photoCount == 4)
        #expect(harness.recorder.triggerCount == 1)
    }

    @Test(
        "CAP-04 V71 연결 없음에서 셔터와 확정 → 썸네일 카드, 큐 1장(captured), S05 사진 수 1 늘어남. 대조군: 연결 복구 알림 → 등록 1번"
    )
    func offlineCaptureStaysQueued() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let api = FakePhotoUploadAPI()
        api.scriptRegister(.failure(UploadQueueFixtures.offline))
        let harness = ReadingCaptureHarness(directory: directory, serverPhotoCount: 0, api: api)
        await harness.model.onAppear()
        #expect(harness.model.photoCountText == "사진 0장")

        let capture = try await harness.openedCamera()
        await capture.shutter(CaptureFixtures.raw)

        #expect(capture.card == .thumbnail)

        await capture.close()
        #expect(harness.recorder.triggerCount == 1)
        // 확정 뒤 올리기를 한 번 돌림: 연결이 없다
        await harness.upload.queue.trigger()

        let queued = await harness.upload.queue.items()
        #expect(queued.count == 1)
        let meta = try #require(queued.first)
        #expect(meta.state == .captured)
        #expect(api.registerCalls.count == 1)
        #expect(harness.model.photoCountText == "사진 1장")
        #expect(harness.model.photoCount == 1)

        // 대조군: 연결 복구 알림
        await harness.upload.queue.trigger()

        #expect(api.registerCalls.count == 2)
        #expect(api.registerCalls.map(\.idempotencyKey) == [meta.key, meta.key])
        #expect(await harness.upload.item(meta.key)?.state == .put)
    }
}
