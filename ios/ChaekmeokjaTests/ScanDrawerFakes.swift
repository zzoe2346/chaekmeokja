import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 서랍 API 가짜. 서랍 묶음 만들기·목록·책 정하기를 기록한다.
final class FakeDrawerAPI: DrawerAPI, Sendable {
    private struct State {
        var items: [DrawerItem]
        var startResult: Result<ReadingSession, APIError>
        var setBookResult: Result<ReadingSession, APIError>?
        var startCount = 0
        var setBookCalls: [SetBookCall] = []
    }

    struct SetBookCall: Sendable, Equatable {
        let sessionId: String
        let bookId: String
    }

    private let state: Mutex<State>

    init(
        items: [DrawerItem] = [],
        startResult: Result<ReadingSession, APIError> = .success(
            ScanDrawerFixtures.session(id: "ses_drawer", bookId: nil)),
        setBookResult: Result<ReadingSession, APIError>? = nil
    ) {
        self.state = Mutex(State(items: items, startResult: startResult, setBookResult: setBookResult))
    }

    var startCount: Int { state.withLock { $0.startCount } }
    var setBookCalls: [SetBookCall] { state.withLock { $0.setBookCalls } }

    func startDrawerSession() async throws -> ReadingSession {
        try state.withLock { state in
            state.startCount += 1
            return state.startResult
        }.get()
    }

    func drawer() async throws -> [DrawerItem] {
        state.withLock { $0.items }
    }

    func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession {
        try state.withLock { state in
            state.setBookCalls.append(SetBookCall(sessionId: sessionId, bookId: bookId))
            return state.setBookResult ?? .success(ScanDrawerFixtures.session(id: sessionId, bookId: bookId))
        }.get()
    }
}

enum ScanDrawerFixtures {
    static func session(id: String, bookId: String?, status: SessionStatus = .reviewing) -> ReadingSession {
        ReadingSession(
            id: id, bookId: bookId, status: status, startedAt: UploadQueueFixtures.now,
            endedAt: UploadQueueFixtures.now, photoCount: 0)
    }

    static func item(_ sessionId: String, photos: Int) -> DrawerItem {
        DrawerItem(
            sessionId: sessionId, capturedAt: UploadQueueFixtures.now, photoCount: photos,
            photoIds: (0..<min(photos, 3)).map { "ph_\(sessionId)_\($0)" })
    }

    static func photo() -> ProcessedPhoto {
        ProcessedPhoto(jpeg: UploadQueueFixtures.jpeg, pixelWidth: 1_000, pixelHeight: 800, blurScore: 0.9)
    }
}

/// 스캔 화면 모델과 그 가짜. 사진은 촬영을 거치지 않고 `add`로 넣는다.
@MainActor
final class ScanHarness {
    let directory = UploadQueueDirectory()
    let queue: UploadQueue
    let drawerAPI: FakeDrawerAPI
    let sessionAPI: FakeSessionReadingAPI
    private(set) var model: ScanModel!
    private(set) var finished: [String] = []
    private(set) var deferredCount = 0
    private(set) var cancelCount = 0

    init(drawerAPI: FakeDrawerAPI = FakeDrawerAPI()) {
        self.drawerAPI = drawerAPI
        self.sessionAPI = FakeSessionReadingAPI(end: [.success(ScanDrawerFixtures.session(id: "ses_any", bookId: nil))])
        self.queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: FakePhotoUploadAPI(),
            uploader: RecordingBackgroundUploader(),
            now: { UploadQueueFixtures.now }
        )
        model = ScanModel(
            makeCapture: { scan in
                CaptureModel(
                    sessionId: "",
                    camera: FakeCameraAccess(.authorized),
                    processor: ScriptedPhotoProcessor(scores: [0.9]),
                    photoLibrary: NoPhotoLibrary(),
                    uploadQueue: nil,
                    config: { nil },
                    photoCount: { [weak scan] in scan?.photoCount ?? 0 },
                    openURL: { _ in },
                    triggerUploads: {},
                    onConfirmed: {},
                    onClose: { [weak scan] in scan?.captureClosed() },
                    onEndReading: {},
                    photoSink: { [weak scan] photo in scan?.add(photo) }
                )
            },
            makeBookPicker: { scan in
                BookPickerModel(
                    store: DataStore(booksAPI: FakeBookListAPI()),
                    sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_book")),
                    finishedBookCount: 0,
                    onStarted: { [weak scan] id in scan?.sessionStarted(id: id) },
                    onDefer: { [weak scan] in scan?.deferToDrawer() }
                )
            },
            sessionAPI: sessionAPI,
            uploadQueue: queue,
            config: { nil },
            triggerUploads: {},
            now: { UploadQueueFixtures.now },
            onCancel: { [unowned self] in cancelCount += 1 },
            onFinished: { [unowned self] id in finished.append(id) },
            drawerAPI: drawerAPI,
            onDeferred: { [unowned self] in deferredCount += 1 }
        )
    }

    func tearDown() { directory.tearDown() }
}
