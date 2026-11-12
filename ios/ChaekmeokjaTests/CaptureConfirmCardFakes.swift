import APIClient
import Foundation

@testable import Chaekmeokja

/// 확인 카드(CAP-01·02·10, REV-08) 테스트가 쓰는 가짜와 도우미.

/// S05 사진 수 가짜. `growsOnConfirm`이면 확정(`onConfirmed`)마다 1 늘어난다(S05가 다시 세는 것처럼).
@MainActor
final class ConfirmPhotoCount {
    private(set) var value: Int
    let growsOnConfirm: Bool

    init(_ value: Int, growsOnConfirm: Bool) {
        self.value = value
        self.growsOnConfirm = growsOnConfirm
    }

    func confirmed() {
        if growsOnConfirm { value += 1 }
    }
}

/// `CaptureModel` 하나(보통·다시 찍기 모드)와 그 가짜. 큐는 임시 폴더에 둔다.
///
/// - `confirmGate`: 주면 `onConfirmed`가 이 문에서 기다린다. 앞 저장이 끝나기 전에 다음 호출이 들어가게 할 때 쓴다.
/// - `blockQueueWrites()`: 큐의 사용자 폴더 자리에 파일을 두어 사진 쓰기가 실패하게 한다. `unblockQueueWrites()`로 되돌린다.
@MainActor
struct ConfirmCardHarness {
    let model: CaptureModel
    let processor: ScriptedPhotoProcessor
    let clock: CleanupClock
    let recorder: CaptureRecorder
    let photoCount: ConfirmPhotoCount
    let upload: UploadQueueHarness
    let directory: UploadQueueDirectory

    init(
        directory: UploadQueueDirectory,
        mode: CaptureMode = .normal,
        scores: [Double] = [0.8],
        config: AppConfig = CaptureFixtures.config(),
        photoCount: Int = 0,
        photoCountGrowsOnConfirm: Bool = false,
        confirmGate: UploadGate? = nil
    ) {
        let processor = ScriptedPhotoProcessor(scores: scores)
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let count = ConfirmPhotoCount(photoCount, growsOnConfirm: photoCountGrowsOnConfirm)
        let upload = UploadQueueHarness(directory: directory)
        self.processor = processor
        self.clock = clock
        self.recorder = recorder
        self.photoCount = count
        self.upload = upload
        self.directory = directory
        self.model = CaptureModel(
            sessionId: UploadQueueFixtures.sessionId,
            mode: mode,
            camera: FakeCameraAccess(.authorized),
            processor: processor,
            photoLibrary: CountingPhotoLibrary(),
            uploadQueue: upload.queue,
            config: { config },
            photoCount: { count.value },
            now: { clock.now },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            onConfirmed: {
                recorder.confirmed()
                count.confirmed()
                if let confirmGate { await confirmGate.wait() }
            },
            onClose: { recorder.close() },
            onEndReading: { recorder.endReading() }
        )
    }

    /// 큐가 가진 사진 전부.
    func queued() async -> [PhotoMeta] {
        await upload.queue.items()
    }

    /// 화면을 열고 셔터를 한 번 누른다.
    func openAndShoot() async {
        await model.onAppear()
        await model.shutter(CaptureFixtures.raw)
    }

    /// 큐의 사용자 폴더(`Photos/<userId>`)를 지우고 그 자리에 파일을 둔다. 그 뒤 사진 쓰기는 실패한다.
    func blockQueueWrites() throws {
        let userDirectory = directory.userDirectory()
        try? FileManager.default.removeItem(at: userDirectory)
        try Data("blocked".utf8).write(to: userDirectory)
    }

    /// `blockQueueWrites()`가 둔 파일을 지운다. 큐가 다음 쓰기에서 폴더를 다시 만든다.
    func unblockQueueWrites() throws {
        try FileManager.default.removeItem(at: directory.userDirectory())
    }
}

/// `condition`이 참이 될 때까지 짧게 기다린다. 화면 모델과 같은 MainActor에서 돈다.
@MainActor
func waitOnMain(timeout: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}
