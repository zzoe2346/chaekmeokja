import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 세션당 사진 한도(P-CAP-04): 앱이 먼저 막기와 서버 409를 받았을 때.
@MainActor
@Suite
struct CapturePhotoLimitTests {
    @Test(
        "P-CAP-04 V24 maxPhotosPerSession 3, S05 사진 수 3 → 셔터가 v2-PhotoLimit, 문구의 숫자 3장, 큐 그대로. 독서 끝 → POST …/end 1번. 대조군: 사진 수 2 → 찍힘"
    )
    func shutterAtLimitShowsPhotoLimit() async throws {
        let fullDirectory = UploadQueueDirectory()
        defer { fullDirectory.tearDown() }
        let full = ReadingCaptureHarness(
            directory: fullDirectory, serverPhotoCount: 3,
            config: CaptureFixtures.config(maxPhotosPerSession: 3))
        await full.model.onAppear()
        #expect(full.model.photoCount == 3)
        let capture = try await full.openedCamera()

        await capture.shutter(CaptureFixtures.raw)

        #expect(capture.showsPhotoLimit)
        #expect(capture.photoLimitText == "이번 독서에서는 3장까지 찍을 수 있어요")
        #expect(capture.card == nil)
        #expect(await full.upload.queue.items().isEmpty)

        // 닫기 → 카메라에 남음
        capture.dismissPhotoLimit()

        #expect(capture.showsPhotoLimit == false)
        #expect(full.model.capture != nil)

        // 다시 셔터 → 한도, 독서 끝
        await capture.shutter(CaptureFixtures.raw)
        #expect(capture.showsPhotoLimit)

        await capture.endReadingFromLimit()

        #expect(full.sessionAPI.endCalls.count == 1)
        #expect(full.model.capture == nil)
        #expect(await full.upload.queue.items().isEmpty)

        // 대조군: 사진 수 2
        let roomDirectory = UploadQueueDirectory()
        defer { roomDirectory.tearDown() }
        let room = ReadingCaptureHarness(
            directory: roomDirectory, serverPhotoCount: 2,
            config: CaptureFixtures.config(maxPhotosPerSession: 3))
        await room.model.onAppear()
        let roomCapture = try await room.openedCamera()

        await roomCapture.shutter(CaptureFixtures.raw)

        #expect(roomCapture.showsPhotoLimit == false)
        #expect(roomCapture.card == .thumbnail)

        await roomCapture.close()

        #expect(await room.upload.queue.items().count == 1)
        #expect(room.sessionAPI.endCalls.isEmpty)
    }

    @Test(
        "P-CAP-04 V35 등록 409 PHOTO_LIMIT_REACHED, S05가 보이는 중 → 큐에서 지워짐, v2-PhotoLimit 보임. 대조군: 다른 세션 사진의 409 → 보이지 않음"
    )
    func registerLimitShowsPhotoLimitOnReading() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let api = FakePhotoUploadAPI()
        let harness = ReadingCaptureHarness(directory: directory, serverPhotoCount: 1, api: api)
        await harness.model.onAppear()
        #expect(harness.model.showsPhotoLimit == false)

        let watching = Task { await harness.model.watchUploads() }
        defer { watching.cancel() }
        // 구독이 붙을 시간
        try await Task.sleep(for: .milliseconds(100))

        // 대조군: 다른 세션 사진의 409
        api.scriptRegister(.failure(CaptureFixtures.photoLimitReached))
        try await harness.enqueuePhoto(sessionId: "se_other")
        await harness.upload.queue.trigger()

        #expect(await harness.upload.queue.items().isEmpty)
        let showedForOther = await waitForPhotoLimit(harness.model, timeout: .milliseconds(300))
        #expect(showedForOther == false)

        // 이 세션 사진의 409
        api.scriptRegister(.failure(CaptureFixtures.photoLimitReached))
        try await harness.enqueuePhoto(shotOrder: 2)
        await harness.upload.queue.trigger()

        #expect(await harness.upload.queue.items().isEmpty)
        #expect(await harness.upload.queue.pendingCount(sessionId: "se_1") == 0)
        let showed = await waitForPhotoLimit(harness.model, timeout: .seconds(3))
        #expect(showed)
        #expect(harness.model.capture == nil)
    }
}

/// `showsPhotoLimit`이 켜지기를 짧게 기다린다. 화면 모델과 같은 MainActor에서 돈다.
@MainActor
private func waitForPhotoLimit(_ model: ReadingModel, timeout: Duration) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
        if model.showsPhotoLimit { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return model.showsPhotoLimit
}
