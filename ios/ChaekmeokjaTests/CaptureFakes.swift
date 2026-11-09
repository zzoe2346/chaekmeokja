import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 촬영(S06) 테스트가 쓰는 가짜와 도우미.

/// 카메라 권한 가짜. 처음 묻기에 줄 답을 정해 둔다.
final class FakeCameraAccess: CameraAccess, Sendable {
    private struct State {
        var status: CameraAuthorization
        var requestCount = 0
    }

    private let state: Mutex<State>
    private let grants: Bool

    init(_ status: CameraAuthorization, grants: Bool = false) {
        self.state = Mutex(State(status: status))
        self.grants = grants
    }

    /// `requestAccess()`가 불린 횟수.
    var requestCount: Int {
        state.withLock { $0.requestCount }
    }

    func authorization() async -> CameraAuthorization {
        state.withLock { $0.status }
    }

    func requestAccess() async -> Bool {
        let grants = self.grants
        state.withLock { state in
            state.requestCount += 1
            state.status = grants ? .authorized : .denied
        }
        return grants
    }
}

/// 전처리 가짜. 넣은 흐림 점수를 차례로 준다(하나 남으면 계속). JPEG는 늘 `UploadQueueFixtures.jpeg`.
final class ScriptedPhotoProcessor: PhotoProcessing, Sendable {
    private struct State {
        var scores: [Double]
        var callCount = 0
    }

    private let state: Mutex<State>

    init(scores: [Double]) {
        self.state = Mutex(State(scores: scores))
    }

    /// `process(_:)`가 불린 횟수.
    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func process(_ data: Data) async throws -> ProcessedPhoto {
        let score = state.withLock { state -> Double in
            state.callCount += 1
            if state.scores.count > 1 { return state.scores.removeFirst() }
            return state.scores.first ?? 0.8
        }
        return ProcessedPhoto(jpeg: UploadQueueFixtures.jpeg, pixelWidth: 1_000, pixelHeight: 800, blurScore: score)
    }
}

/// 사진 보관함 가짜. 불린 횟수만 센다(P-CAP-05에서는 늘 0이어야 한다).
final class CountingPhotoLibrary: PhotoLibrarySaving, Sendable {
    private let count = Mutex(0)

    var saveCount: Int {
        count.withLock { $0 }
    }

    func save(_ jpeg: Data) async throws {
        count.withLock { $0 += 1 }
    }
}

/// `CaptureModel`·`ReadingModel`의 바깥 콜백으로 받은 것.
@MainActor
final class CaptureRecorder {
    private(set) var openedURLs: [URL] = []
    private(set) var triggerCount = 0
    private(set) var confirmedCount = 0
    private(set) var closeCount = 0
    private(set) var endReadingCount = 0

    func open(_ url: URL) {
        openedURLs.append(url)
    }

    func trigger() {
        triggerCount += 1
    }

    func confirmed() {
        confirmedCount += 1
    }

    func close() {
        closeCount += 1
    }

    func endReading() {
        endReadingCount += 1
    }
}

enum CaptureFixtures {
    /// 셔터를 누르는 시각. 정수 초라 2.5초·4초를 더해도 오차가 없다.
    static let shotAt = Date(timeIntervalSince1970: 1_794_200_000)
    /// 카메라가 준 원본 대신 쓰는 바이트(전처리 가짜는 내용을 보지 않는다).
    static let raw = Data([0xFF, 0xD8, 0xFF, 0xE1]) + Data(repeating: 0x33, count: 64) + Data([0xFF, 0xD9])
    static let photoLimitReached = APIError.server(
        status: 409, code: "PHOTO_LIMIT_REACHED", message: "이번 독서에서 찍을 수 있는 사진을 다 찍었어요")

    static func config(
        blurWarnBelow: Double = 0.3, thumbnailSeconds: Double = 2.5, maxPhotosPerSession: Int = 50
    ) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            blurWarnBelow: blurWarnBelow,
            thumbnailSeconds: thumbnailSeconds,
            maxPhotosPerSession: maxPhotosPerSession
        )
    }

    /// `shotAt`에서 그 초만큼 지난 시각.
    static func afterShot(_ seconds: TimeInterval) -> Date {
        shotAt.addingTimeInterval(seconds)
    }

    /// 폴더 아래 어디든 `photo.jpg`가 있는지.
    static func hasAnyPhotoFile(under directory: URL) -> Bool {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        else { return false }
        for case let url as URL in enumerator where url.lastPathComponent == "photo.jpg" {
            return true
        }
        return false
    }
}

/// `CaptureModel` 하나(보통 모드)와 그 가짜. 큐는 임시 폴더에 둔다.
@MainActor
struct CaptureHarness {
    let model: CaptureModel
    let camera: FakeCameraAccess
    let processor: ScriptedPhotoProcessor
    let library: CountingPhotoLibrary
    let clock: CleanupClock
    let recorder: CaptureRecorder
    let upload: UploadQueueHarness

    init(
        directory: UploadQueueDirectory,
        scores: [Double] = [0.8],
        config: AppConfig = CaptureFixtures.config(),
        photoCount: Int = 0,
        camera: FakeCameraAccess = FakeCameraAccess(.authorized)
    ) {
        let processor = ScriptedPhotoProcessor(scores: scores)
        let library = CountingPhotoLibrary()
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let upload = UploadQueueHarness(directory: directory)
        self.camera = camera
        self.processor = processor
        self.library = library
        self.clock = clock
        self.recorder = recorder
        self.upload = upload
        self.model = CaptureModel(
            sessionId: UploadQueueFixtures.sessionId,
            camera: camera,
            processor: processor,
            photoLibrary: library,
            uploadQueue: upload.queue,
            config: { config },
            photoCount: { photoCount },
            now: { clock.now },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            onConfirmed: { recorder.confirmed() },
            onClose: { recorder.close() },
            onEndReading: { recorder.endReading() }
        )
    }

    /// 큐가 가진 사진 전부.
    func queued() async -> [PhotoMeta] {
        await upload.queue.items()
    }
}

/// 카메라 가짜를 붙인 `ReadingModel`(S05) 하나. 큐는 임시 폴더에 둔다.
@MainActor
struct ReadingCaptureHarness {
    let model: ReadingModel
    let sessionAPI: FakeSessionReadingAPI
    let processor: ScriptedPhotoProcessor
    let library: CountingPhotoLibrary
    let clock: CleanupClock
    let recorder: CaptureRecorder
    let exits: ReadingExitRecorder
    let upload: UploadQueueHarness

    init(
        directory: UploadQueueDirectory,
        serverPhotoCount: Int,
        scores: [Double] = [0.8],
        config: AppConfig = CaptureFixtures.config(),
        end: [Result<ReadingSession, APIError>] = [.success(ReadingFixtures.session(status: .done))],
        api: FakePhotoUploadAPI = FakePhotoUploadAPI()
    ) {
        let sessionAPI = FakeSessionReadingAPI(
            session: [.success(ReadingFixtures.session(status: .open, photoCount: serverPhotoCount))],
            end: end
        )
        let bookDetailAPI = FakeBookDetailAPI(
            .success(BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle)))
        let processor = ScriptedPhotoProcessor(scores: scores)
        let library = CountingPhotoLibrary()
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let exits = ReadingExitRecorder()
        let upload = UploadQueueHarness(directory: directory, api: api)
        self.sessionAPI = sessionAPI
        self.processor = processor
        self.library = library
        self.clock = clock
        self.recorder = recorder
        self.exits = exits
        self.upload = upload
        self.model = ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: sessionAPI,
            bookDetailAPI: bookDetailAPI,
            uploadQueue: upload.queue,
            now: { clock.now },
            onRoute: { route in exits.route(route) },
            onNotFound: { exits.notFound() },
            camera: FakeCameraAccess(.authorized),
            processor: processor,
            photoLibrary: library,
            config: { config },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() }
        )
    }

    /// 아직 등록하지 않은 사진 한 장을 큐에 넣는다(서버를 부르지 않는다).
    func enqueuePhoto(sessionId: String = ReadingFixtures.sessionId, shotOrder: Int = 1) async throws {
        try await upload.queue.enqueue(
            sessionId: sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: shotOrder, blurScore: 0.8)
    }

    /// 카메라를 열고 권한을 확인한 S06. 열리지 않으면 던진다.
    func openedCamera() async throws -> CaptureModel {
        model.openCamera()
        let capture = try requireCapture(model.capture)
        await capture.onAppear()
        return capture
    }
}

/// 카메라가 떠 있지 않으면 던진다.
private func requireCapture(_ capture: CaptureModel?) throws -> CaptureModel {
    guard let capture else { throw CocoaError(.featureUnsupported) }
    return capture
}
