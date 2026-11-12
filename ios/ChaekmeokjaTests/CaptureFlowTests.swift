import APIClient
import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// S06 촬영: 권한, 썸네일 카드, 다시 찍기, 흐림 카드.
@MainActor
@Suite
struct CaptureFlowTests {
    @Test("CAP-01 V19 카메라 권한 거절 → v2-CameraDenied, 설정 열기 → 연 주소가 앱 설정 주소. 대조군: 허용 → 미리 보기")
    func deniedCameraOpensSettings() async throws {
        let deniedDirectory = UploadQueueDirectory()
        defer { deniedDirectory.tearDown() }
        let denied = CaptureHarness(directory: deniedDirectory, camera: FakeCameraAccess(.denied))

        await denied.model.onAppear()

        #expect(denied.model.isDenied)
        #expect(denied.model.isPreviewing == false)

        denied.model.openSettings()

        let settingsURL = try #require(URL(string: UIApplication.openSettingsURLString))
        #expect(denied.recorder.openedURLs == [settingsURL])

        // 대조군: 허용
        let allowedDirectory = UploadQueueDirectory()
        defer { allowedDirectory.tearDown() }
        let allowed = CaptureHarness(directory: allowedDirectory, camera: FakeCameraAccess(.authorized))

        await allowed.model.onAppear()

        #expect(allowed.model.isPreviewing)
        #expect(allowed.model.isDenied == false)
        #expect(allowed.recorder.openedURLs.isEmpty)
    }

    @Test(
        "CAP-02 V21 썸네일 카드에서 다시 찍기 → 큐 0장, 사진 파일 없음, 서버 호출 0번"
    )
    func retakeDiscardsWithoutServer() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = CaptureHarness(directory: directory, scores: [0.8])
        await harness.model.onAppear()

        await harness.model.shutter(CaptureFixtures.raw)
        #expect(harness.model.card == .thumbnail)

        harness.model.retake()

        #expect(harness.model.card == nil)
        #expect(await harness.queued().isEmpty)
        #expect(CaptureFixtures.hasAnyPhotoFile(under: directory.url) == false)
        #expect(harness.upload.api.registerCalls.isEmpty)
        #expect(harness.upload.api.uploadedCalls.isEmpty)
        #expect(harness.upload.uploader.starts.isEmpty)
        #expect(harness.recorder.triggerCount == 0)
        #expect(harness.recorder.closeCount == 0)

    }

    @Test(
        "CAP-03 V22 흐림 점수 0.29 → 흐림 카드, 셔터 꺼짐 / 0.3 → 썸네일 카드. 흐림 카드 그대로 쓰기 → 큐 1장, blurScore 0.29 / 다시 찍기 → 큐 0장"
    )
    func blurCardBelowThreshold() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let blurry = CaptureHarness(
            directory: directory, scores: [0.29], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await blurry.model.onAppear()

        await blurry.model.shutter(CaptureFixtures.raw)

        #expect(blurry.model.card == .blur)
        #expect(blurry.model.isShutterEnabled == false)

        // 다시 찍기 → 버림
        blurry.model.retake()

        #expect(blurry.model.card == nil)
        #expect(blurry.model.isShutterEnabled)
        #expect(await blurry.queued().isEmpty)
        #expect(blurry.recorder.closeCount == 0)

        // 그대로 쓰기 → 확정 후 S05
        await blurry.model.shutter(CaptureFixtures.raw)
        #expect(blurry.model.card == .blur)

        await blurry.model.useAnyway()

        let queued = await blurry.queued()
        #expect(queued.count == 1)
        #expect(queued.first?.blurScore == 0.29)
        #expect(queued.first?.state == .captured)
        #expect(blurry.recorder.closeCount == 1)

        // 경계: 0.3은 기준 미만이 아니다
        let edgeDirectory = UploadQueueDirectory()
        defer { edgeDirectory.tearDown() }
        let edge = CaptureHarness(
            directory: edgeDirectory, scores: [0.3], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await edge.model.onAppear()

        await edge.model.shutter(CaptureFixtures.raw)

        #expect(edge.model.card == .thumbnail)
    }

    @Test("CAP-03 V23 blurWarnBelow를 app-config에서 0.5로 받음 → 점수 0.45가 흐림 카드. 대조군: 0.3 → 썸네일 카드")
    func blurThresholdComesFromConfig() async throws {
        let raisedDirectory = UploadQueueDirectory()
        defer { raisedDirectory.tearDown() }
        let raised = CaptureHarness(
            directory: raisedDirectory, scores: [0.45], config: CaptureFixtures.config(blurWarnBelow: 0.5))
        await raised.model.onAppear()

        await raised.model.shutter(CaptureFixtures.raw)

        #expect(raised.model.card == .blur)

        // 대조군: 0.3
        let defaultDirectory = UploadQueueDirectory()
        defer { defaultDirectory.tearDown() }
        let standard = CaptureHarness(
            directory: defaultDirectory, scores: [0.45], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await standard.model.onAppear()

        await standard.model.shutter(CaptureFixtures.raw)

        #expect(standard.model.card == .thumbnail)
    }
}
