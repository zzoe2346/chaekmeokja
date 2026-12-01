import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 찍기(S06): 카메라가 준비되기 전 상태와 위 띠·확인 카드 문구(SEO-232 V2).
@MainActor
@Suite
struct SessionCapturePrepareTests {
    @Test(
        "SEO-232 V2 카메라 설정을 막아 둠 → 만든 직후와 설정 중 isPreparingCamera true, 셔터 꺼짐, 셔터 눌러도 처리 0번 / 설정 끝 → false, isPreviewing true, 셔터 켜짐",
        .timeLimit(.minutes(1))
    )
    func preparingUntilCameraIsSetUp() async {
        let gate = UploadGate()
        let processor = ScriptedPhotoProcessor(scores: [0.8])
        let model = Self.model(
            camera: FakeCameraAccess(.authorized), setup: HeldCameraSetup(gate: gate, ready: true),
            processor: processor)

        #expect(model.isPreparingCamera == true)

        let appear = Task { await model.onAppear() }
        await gate.arrival()

        #expect(model.isPreparingCamera == true)
        #expect(model.isPreviewing == false)
        #expect(model.isShutterEnabled == false)
        await model.shutter(CaptureFixtures.raw)
        #expect(processor.callCount == 0)
        #expect(model.card == nil)

        gate.open()
        await appear.value

        #expect(model.isPreparingCamera == false)
        #expect(model.isPreviewing == true)
        #expect(model.isShutterEnabled == true)
    }

    @Test(
        "SEO-232 V2 카메라 권한 거절 → isPreparingCamera false, isDenied true / 카메라 설정 실패(카메라 없음) → false, isCameraUnavailable true. 대조군: 만든 직후는 true"
    )
    func notPreparingWhenDeniedOrUnavailable() async {
        let deniedGate = UploadGate()
        deniedGate.open()
        let denied = Self.model(
            camera: FakeCameraAccess(.denied), setup: HeldCameraSetup(gate: deniedGate, ready: true),
            processor: ScriptedPhotoProcessor(scores: [0.8]))
        #expect(denied.isPreparingCamera == true)

        await denied.onAppear()

        #expect(denied.isDenied == true)
        #expect(denied.isPreparingCamera == false)

        let missingGate = UploadGate()
        missingGate.open()
        let missing = Self.model(
            camera: FakeCameraAccess(.authorized), setup: HeldCameraSetup(gate: missingGate, ready: false),
            processor: ScriptedPhotoProcessor(scores: [0.8]))
        #expect(missing.isPreparingCamera == true)

        await missing.onAppear()

        #expect(missing.isCameraUnavailable == true)
        #expect(missing.isPreparingCamera == false)
    }

    @Test(
        "SEO-232 V2 보통 모드 사진 2장 → 위 띠 \"사진 2장\", 확인 카드 \"3번째 사진\". 대조군: 다시 찍기 모드 → \"이 쪽을 다시 찍어요\", \"이 쪽을 이 사진으로 바꿔요\""
    )
    func headerAndPendingCopy() async {
        let normal = Self.model(
            camera: FakeCameraAccess(.authorized), setup: ReadyCameraSetup(),
            processor: ScriptedPhotoProcessor(scores: [0.8]), photoCount: 2)

        #expect(normal.headerDetail == "사진 2장")
        #expect(normal.pendingDetail == "3번째 사진")

        // 대조군: 다시 찍기 모드 문구는 그대로.
        let retake = Self.model(
            camera: FakeCameraAccess(.authorized), setup: ReadyCameraSetup(),
            processor: ScriptedPhotoProcessor(scores: [0.8]), photoCount: 2,
            mode: .retake(replacesPhotoId: "p-1", shotOrder: 3))

        #expect(retake.headerDetail == "이 쪽을 다시 찍어요")
        #expect(retake.pendingDetail == "이 쪽을 이 사진으로 바꿔요")
    }

    // MARK: - 도우미

    private static func model(
        camera: FakeCameraAccess, setup: any CameraSetup, processor: ScriptedPhotoProcessor, photoCount: Int = 0,
        mode: CaptureMode = .normal
    ) -> CaptureModel {
        let config = CaptureFixtures.config()
        return CaptureModel(
            sessionId: UploadQueueFixtures.sessionId,
            mode: mode,
            camera: camera,
            cameraSetup: setup,
            processor: processor,
            photoLibrary: CountingPhotoLibrary(),
            uploadQueue: nil,
            config: { config },
            photoCount: { photoCount },
            openURL: { _ in },
            triggerUploads: {},
            onConfirmed: {},
            onClose: {},
            onEndReading: {}
        )
    }
}

/// 카메라 설정(입력·출력 붙이기)을 문이 열릴 때까지 붙잡는 가짜. 문에 닿은 것은 `UploadGate.arrival()`로 안다.
private final class HeldCameraSetup: CameraSetup, Sendable {
    private let gate: UploadGate
    private let ready: Bool

    init(gate: UploadGate, ready: Bool) {
        self.gate = gate
        self.ready = ready
    }

    func configure() async -> Bool {
        await gate.wait()
        return ready
    }
}
